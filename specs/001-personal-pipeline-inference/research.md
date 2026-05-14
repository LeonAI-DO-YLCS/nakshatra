# Research: Nakshatra Personal Distributed Pipeline Inference

**Feature**: 001-personal-pipeline-inference  
**Date**: 2026-05-14

## 1. Current Nakshatra Code and Patch Map to Pipeline Path

### Decision

The existing Nakshatra v0.1 codebase provides a complete localhost and cross-machine pipeline that works for LLaMA-3.x architectures. The feature leverages this directly, with architecture-specific patch extensions for Qwen3.5.

### Rationale

The code inspection revealed:

| Component | File | Role in This Feature |
|-----------|------|---------------------|
| M4 patches (7 files) | `experiments/v0.0/m4_patches/` | Enable partial GGUF loading. 5 patches for LLaMA (`llama-model.h`, `llama-model.cpp`, `llama-model-loader.cpp`, `models/llama.cpp`, `llama-graph.cpp`) + 2 for Qwen3MoE (`llama-model.cpp.qwen3moe.patch`, `models/qwen3moe.cpp.patch`) |
| Partial GGUF generator | `experiments/v0.0/partial_gguf.py` | Reads source GGUF, writes sub-GGUF with `nakshatra.layer_range_start/end` metadata. Used for slice creation. |
| C++ worker daemon | `experiments/v0.0/worker_daemon.cpp` | Framed binary protocol over stdin/stdout with `CMD_TOKEN_DECODE` (1), `CMD_EMBD_DECODE` (2), `CMD_INFO` (3). Handles KV-cache management via `keep_kv` flag. |
| Python gRPC worker | `scripts/worker.py` | Spawns C++ daemon, exposes `Info`/`Forward`/`Inference` RPCs. Already has idempotency cache (M0.5.2) and push support (M0.5.3). |
| Chain client | `scripts/client.py` | Tokenizer, chain walker, recovery loop. Supports `--config` (static YAML) and `--registry` (dynamic). |
| Cluster validator | `scripts/validate_cluster.py` | Pre-flight YAML schema + gRPC Info reachability check. Validates contiguous partition. |
| Proto contract | `proto/nakshatra.proto` | gRPC service definition: `Info`, `Forward`, `Inference` (bidi streaming). |

**Architecture gap**: The existing M4 patches target `models/llama.cpp` and `models/qwen3moe.cpp`. Qwen3.5 uses a distinct architecture (`qwen35`). The patch for `models/qwen3moe.cpp` may or may not apply directly. This must be verified during implementation step 1 (code inspection). If Qwen3.5 uses the same model backend as Qwen3MoE, the patch applies. If not, a new per-arch patch is needed.

**Pipeline path**: The v0.1 pipeline (tokenizer on client → worker[0] token_ids → worker[1..N-2] hidden → worker[N-1] top token) is already implemented and tested for LLaMA. This feature exercises the same path for Qwen3.5.

### Alternatives Considered

- Rewriting worker/client from scratch: Rejected. Existing code works for LLaMA and is well-tested. Risk is in architecture support, not pipeline logic.
- Using `Inference` streaming from the start: Rejected. Constitution mandates plain pipeline first. Use `Forward` RPC for initial correctness gates, then add streaming later.

## 2. Patched llama.cpp Build Location and Base Commit Strategy

### Decision

Use a **separate git worktree** at `~/LeonAI_DO/dev/llama.cpp-nakshatra` so the clean upstream checkout at `~/LeonAI_DO/dev/llama.cpp` is never patched. Build inside that worktree at `~/LeonAI_DO/dev/llama.cpp-nakshatra/build-nakshatra-local`. Record the upstream base commit in `docs/terminal-execution/003-base-commit.txt` before creating the worktree.

### Rationale

- **Clean separation**: The clean upstream `~/LeonAI_DO/dev/llama.cpp` remains untouched for full-model baseline comparisons. The worktree `~/LeonAI_DO/dev/llama.cpp-nakshatra` is the patched source tree. Both share the same `.git` objects (no disk duplication), but edits are in independent working trees.
- **Git worktree**: `git worktree add ../llama.cpp-nakshatra <base-commit>` creates an isolated checkout at the pinned commit. Patches are applied to this checkout only. The clean checkout continues to track upstream normally.
- **Base commit**: The current upstream HEAD is `834a243664114487f99520370a7a7b00fc7a486f` ("ggml-webgpu: Enable NVIDIA self-hosted CI (#22976)"). Used as the worktree base. This is committed to `docs/terminal-execution/003-base-commit.txt` before worktree creation so the commit is verifiable without reading git objects.
- **Build isolation**: `build-nakshatra-local` is a CMake build directory inside the worktree, fully separate from `build-cuda-local` in the clean checkout.

**Setup commands**:
```bash
# In the clean checkout:
cd ~/LeonAI_DO/dev/llama.cpp
git rev-parse HEAD > ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/003-base-commit.txt
BASE=$(cat ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/003-base-commit.txt)
git worktree add ../llama.cpp-nakshatra "$BASE"

# Then apply patches to ~/LeonAI_DO/dev/llama.cpp-nakshatra (never to ~/LeonAI_DO/dev/llama.cpp):
cd ~/LeonAI_DO/dev/llama.cpp-nakshatra
for p in ~/LeonAI_DO/dev/nakshatra/experiments/v0.0/m4_patches/*.patch; do
    patch -p1 < "$p"
done
export PATH=/usr/local/cuda/bin:$PATH
export CUDA_HOME=/usr/local/cuda
mkdir -p build-nakshatra-local && cd build-nakshatra-local
cmake -DGGML_CUDA=ON ..
cmake --build . --target llama-nakshatra-worker -j
```

### Alternatives Considered

- Patching the clean checkout directly: Rejected. Violates constitution XI ("Keep a clean upstream llama.cpp checkout separate from patched builds"). Would risk contaminating the baseline.
- Full separate clone: Rejected earlier, but git worktree achieves the same isolation without duplicating `.git` objects.
- Build inside Nakshatra repo: Rejected. The C++ daemon must link against patched libllama, which lives in the llama.cpp source tree.

## 3. Small-Model Partial GGUF Slicing Approach

### Decision

Use `experiments/v0.0/partial_gguf.py` with `--start`/`--end` flags. For Qwen3.5 4B, slice into 3 contiguous ranges: worker 0 (first) [0, K1), worker 1 (middle) [K1, K2), worker 2 (last) [K2, N). Worker 0 gets `--keep-token-embd` (first slice needs token embedding). Worker 2 gets `--keep-output` (last slice needs lm_head).

### Rationale

- **Existing tool**: `partial_gguf.py` is the canonical sub-GGUF generator. It adds `nakshatra.layer_range_start`, `nakshatra.layer_range_end`, `nakshatra.has_token_embd`, `nakshatra.has_lm_head` metadata keys that the patched llama.cpp reads.
- **Qwen3.5 layer count**: Must be determined during implementation (step 1 inspection). Estimated at 48 blocks based on Qwen3.x 4B architecture. The final count comes from GGUF metadata inspection.
- **Slice strategy for 3 workers**: For N layers: worker 0 = [0, N/3), worker 1 = [N/3, 2*N/3), worker 2 = [2*N/3, N). First worker has token embedding; last has lm_head. After initial localhost test with 3 workers, the Kaggle setup uses 2 workers (middle + last) since client + worker 0 both run locally.
- **Qwen3.5 specific**: Must verify tied-embedding behavior. Qwen family typically uses separate embedding and lm_head, but `--keep-token-embd` and `--keep-output` are safe to include regardless.

### Alternatives Considered

- Manual byte-range copying: Rejected. `partial_gguf.py` already handles metadata KVs correctly and sets Nakshatra-specific keys.
- 2-worker split: Considered for simplicity, but 3 workers exercises the middle-worker path which is essential for Kaggle multi-GPU.

## 4. Baseline Comparison Rule and Nondeterminism Handling

### Decision

The correctness rule is: **the distributed chain's selected next-token ID must match the clean full-model baseline's selected next-token ID** for the same prompt, model, context length, and generation settings.

If using GPU paths, nondeterminism may cause logit-level variance but token-level determinism is expected for greedy decoding (temperature=0). If exact activation-byte comparison is needed, use `--gpu-backend cpu` for bit-identical output (documented in README §"GPU outputs are non-deterministic by design").

### Rationale

- **FR-017** defines the rule explicitly: "the selected next token ID from the distributed chain MUST match the selected next token ID from the clean full-model baseline."
- **GPU nondeterminism**: README.md states "GPU outputs are non-deterministic by design (kernel-level). Use `--gpu-backend cpu` for bit-identical regression tests." For this feature, CPU path defines the ground truth; GPU path only needs token-level agreement.
- **Baseline method**: Use `llama-server` (not `llama-cli`) from the clean CUDA build with `--reasoning off` and `--chat-template chatml`. Send a `/v1/chat/completions` request with `chat_template_kwargs: {"enable_thinking": false}` to suppress Qwen3.5 reasoning mode. Extract the first generated token from the response. Save server log, request JSON, response JSON, and extracted token evidence under `docs/terminal-execution/`.

**Why llama-server, not llama-cli**: Qwen3.5 defaults to a reasoning/thinking mode when invoked via `llama-cli` without chat template args. The `llama-server` `/v1/chat/completions` endpoint accepts `chat_template_kwargs.enable_thinking=false` which reliably disables the thinking prefix. The existing local baseline (2026-05-14) also used `llama-server` with no-thinking mode and passed at ~57 tok/s. Using the same method avoids introducing a new failure mode.

### Reference baseline commands:
```bash
# Start server (background):
~/LeonAI_DO/dev/llama.cpp/build-cuda-local/bin/llama-server \
    --model ~/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf \
    --ctx-size 256 --host 127.0.0.1 --port 8080 \
    --reasoning off --chat-template chatml &

# Send completion request:
curl -s http://127.0.0.1:8080/v1/chat/completions \
    -H "Content-Type: application/json" \
    -d '{
      "messages": [{"role": "user", "content": "The capital of France is"}],
      "max_tokens": 1,
      "temperature": 0,
      "chat_template_kwargs": {"enable_thinking": false}
    }'
```

### Alternatives Considered

- Float-exact logit comparison: Rejected for GPU path. Nondeterminism makes this unreliable. CPU path comparison is available for exactness.
- Multi-token sequence comparison: Acceptable extension, but first-token match is the minimum gate (SC-002).

## 5. Worker Diagnostics and Idempotency Requirements

### Decision

The feature is implemented in five sequential phases that match the spec's user stories:

| Phase | RPC | Purpose | Idempotency Mechanism | Quickstart Step |
|-------|-----|---------|----------------------|-----------------|
| P1 | `Forward` | Localhost chain + baseline comparison | Client-side diagnostics (session_id, step_id, hashes logged by client.py) | 11 |
| P2 | `Inference` (stream) | Idempotency validation | Worker-side `_idem_cache` via existing Inference RPC | 12 |
| P3 | `Forward` | Rollback validation | Re-prefill with keep_kv=False | 13 |
| P4 | `Forward` | ngrok TCP transport | Client-side diagnostics | 14 |
| P5 | `Forward` | Kaggle dual-GPU chain | Client-side diagnostics | (separate Kaggle instructions) |

### Rationale

The spec mandates (FR-011, FR-012) that the worker protocol include `session_id`, `step_id`, `start_pos`, `keep_kv`, layer range, dtype, shape, and input hash, and that repeated requests with the same `(session_id, step_id)` return a cached result or fail. However, the current `ForwardRequest` proto message carries only `hidden_in`, `batch`, `n_tokens`, `has_token_ids`, `keep_kv`, `start_pos` — it lacks `session_id` and `step_id`.

The phased approach resolves this without proto changes:

1. **P1 (Forward)**: Diagnostics logged client-side by `client.py`. The `ForwardRequest` proto is untouched.
2. **P2 (Inference)**: The `Inference` RPC and `InferenceStep` message already exist in `proto/nakshatra.proto` with `session_id` and `step_id` fields. The `worker.py` Inference handler (lines 339–520) already has a working `_idem_cache` (M0.5.2). A small diagnostic script (created by the quickstart step) opens an Inference stream, sends a step, sends the same step again, and verifies the cached response matches. No permanent code changes needed.
3. **P3–P5**: Return to Forward-based chain walking. Idempotency is already proven by P2.

### P1 Diagnostics Contract (client-side, using existing `client.py`)

- Client generates `session_id` (UUID) at chain start
- Client assigns incrementing `step_id` per chain step
- Client computes SHA-256 of input payload, logs first 8 hex chars as `input_hash`
- Client computes SHA-256 of each worker's response payload, logs as `output_hash`
- Client logs: `session_id`, `step_id`, `worker_id`, `worker_layer_range`, `start_pos`, `keep_kv`, `input_hash`, `output_hash`, `selected_token_id` (last worker)
- All diagnostics written to `docs/terminal-execution/` log

### P2 Idempotency Contract (worker-side, Inference stream)

- The `InferenceStep` proto message carries:
  | Field | Type | Description |
  |-------|------|-------------|
  | `session_id` | string | Stable across the stream |
  | `step_id` | string | Idempotency key for retries |
  | `prefix_length` | int32 | Tokens already in KV cache |
  | `payload` (oneof) | `token_ids`, `hidden_state`, `logits`, or `error` | Discriminated payload |
- Worker's existing `_idem_get(session_id, step_id)` / `_idem_put(session_id, step_id, result)` cache handles replay
- Same `(session_id, step_id)` → cached response, no KV state mutation, no daemon call
- Requires no proto changes — the `Inference` RPC and `InferenceStep` message already exist

### P2 Diagnostic Script

Since `client.py` does not currently expose the `Inference` RPC, a small diagnostic script is created by the quickstart step 12. It:
1. Opens a gRPC Inference stream to worker 0
2. Gets `hidden_size` via the Info RPC
3. Constructs a zero-filled `hidden_state` payload (n_tokens=1)
4. Sends an `InferenceStep` with session_id + step_id
5. Receives the response and stores it
6. Sends the same `InferenceStep` again
7. Receives the response and verifies it matches the first (byte-identical)
8. Prints PASS if both responses match, FAIL with reason otherwise

This script is saved to `docs/terminal-execution/012-idempotency-test.py` and its output to `docs/terminal-execution/012-idempotency-result.log`. No permanent code changes.

### Rollback Scope Boundary

Rollback validation (P3, spec US3, FR-022) uses the Forward-based re-prefill method: clear KV cache (`keep_kv=False`) and replay the same prompt from position 0. This validates basic state restoration without speculative decoding or MTP. The P2 Inference idempotency gate ensures worker-side replay safety before rollback tests proceed. No draft-based rollback.

## 6. Local Rollback Validation Scope (Excluding MTP and Draft Rollback)

### Decision

Local rollback validation verifies that clearing KV cache and replaying a prompt from scratch produces the same output as the original run. Scope: single-worker replay (no distributed rollback), no speculative decoding, no draft KV restoration.

### Rationale

- **Constitution III**: "Rollback MUST restore every affected state, including the normal attention KV cache."
- **Excluded scope**: MTP (§FR-027), speculative decoding (§FR-027), draft-based rollback. These are deferred to post-MTP features.
- **Simple rollback test**: After a localhost chain produces token T at step S, replay the same prompt from position 0 with KV cleared (keep_kv=False). Verify the same token T is produced. This proves the system can re-prefill without state corruption.
- **Implementation**: The existing `Forward` RPC with `keep_kv=False` already clears KV cache. The test is a client-side orchestration: run step 1, record output, run step 1 again, compare. No worker code changes needed.

### Alternatives Considered

- KV-position rollback (restore to earlier position without re-prefill): Deferred. Requires save/restore of KV state snapshots, which is a v0.5+ feature.

## 7. ngrok TCP gRPC Transport Test Approach

### Decision

Use ngrok TCP tunnel to expose a single worker's gRPC port. The client connects to the public ngrok TCP address. The other worker(s) run on localhost. Transport is validated separately from inference correctness.

### Rationale

- **FR-023** requires transport isolation. The same YAML cluster config schema is used, just with the ngrok public address replacing the localhost or Tailscale address.
- **Worker setup**: Worker 0 runs on localhost:5530. Worker 1 runs on localhost but exposed via `ngrok tcp 5531` → `0.tcp.ngrok.io:XXXXX`. The cluster YAML has worker[1]'s address set to the ngrok public endpoint.
- **Minimal exposure**: Only the gRPC port is tunneled. No shell, SSH, or HTTP endpoint exposed.
- **Test sequence**: (1) Run localhost 2-worker chain → passes. (2) Change worker[1] address to ngrok URL → run same chain → same result proves transport independence.
- **ngrok token**: Provided manually by user in their private environment. Never logged (FR-020).

### Alternatives Considered

- Cloudflare Tunnel: Considered but deferred. Cloudflare Tunnel's gRPC support requires HTTP/2 ALPN which may conflict with plain gRPC. ngrok TCP is simpler and directly tunnels TCP bytes.
- Tailscale: Rejected per constitution X ("Nakshatra MUST NOT assume Tailscale"). Tailscale is used in existing cluster configs but not for this feature's transport test.

## 8. Kaggle Dual-GPU Small-Model Constraints

### Decision

One Kaggle notebook with two Tesla T4 GPUs. GPU 0 serves the middle model slice [K1, K2). GPU 1 serves the final slice [K2, N) plus output head. The client and worker 0 (first slice) run on the local machine. The ngrok tunnel connects local client to the Kaggle workers.

### Rationale

- **FR-026**: "GPU 0 serving the middle slice and GPU 1 serving the final slice plus output head."
- **T4 constraints**: Tesla T4 = 16 GB VRAM. Qwen3.5 4B Q8_K_XL is ~4.7 GB total. Splitting across 2 GPUs means ~2.3 GB per GPU for weights. KV cache for n_ctx=256: hidden_size × n_layers_per_gpu × n_ctx × 2 (K+V) × 2 bytes (FP16) ≈ 3072 × ~24 × 256 × 4 ≈ ~75 MB per GPU. Activation buffers: ~hidden_size × n_tokens × 2 bytes ≈ negligible. Total per GPU: well under 16 GB.
- **Ephemeral rebuild**: Every Kaggle session starts from a fresh notebook. Instructions must include: clone Nakshatra repo, clone/checkout llama.cpp at base commit, apply patches, build patched llama.cpp, download sub-GGUFs from a public source or scp from local, install Python deps, start workers, verify Info reachability.
- **File persistence**: Kaggle's `/kaggle/working/` is ephemeral. Downloaded models and builds disappear on restart. Accept this—the quickstart covers full rebuild.

### Alternatives Considered

- 3 workers on Kaggle: Rejected. Two GPUs means at most 2 workers. Client + worker 0 run locally, reducing Kaggle to 2 workers.
- Local-only (no Kaggle): Rejected. Constitution VIII requires Kaggle validation before target model. Kaggle is the planned cloud GPU source for larger models.

## 9. nvcc Missing from PATH as Pre-Build Risk

### Decision

The quickstart must **verify** nvcc exists and is accessible before any CUDA build step. Do not assume it is present. Check `/usr/local/cuda/bin/nvcc`, verify it's executable, and ensure it's on PATH. Save the verification result to a log.

### Rationale

- **Known state**: `dpkg -l` shows `cuda-toolkit-13-2` is installed. `ls /usr/local/cuda/bin/nvcc` confirms the binary exists at that path. However, `which nvcc` fails because `/usr/local/cuda/bin` is not in the default PATH.
- **Risk**: If `nvcc` is not found, CMake with `-DGGML_CUDA=ON` will either fail or silently fall back to CPU-only, causing workers to start but produce non-deterministic GPU output compared to baseline.
- **Fix**: Add to PATH and set CUDA_HOME before CMake invocation. Document in quickstart.

### Verification approach (to be saved as a log step):
```bash
if [ -x /usr/local/cuda/bin/nvcc ]; then
    echo "PASS: nvcc found at /usr/local/cuda/bin/nvcc"
    /usr/local/cuda/bin/nvcc --version 2>&1 | head -1
else
    echo "FAIL: nvcc not found at /usr/local/cuda/bin/nvcc"
    echo "Install CUDA toolkit or set CUDA_HOME"
    exit 1
fi
```

### Post-verification setup for all CUDA build steps:
```bash
export PATH=/usr/local/cuda/bin:$PATH
export CUDA_HOME=/usr/local/cuda
```

## 10. Architecture-Specific Patch Risk for Qwen3.5

### Decision

Qwen3.5 may or may not share the model backend with Qwen3MoE in llama.cpp. During implementation step 1, inspect `src/models/` for `qwen3*.cpp` files in the llama.cpp source. If `models/qwen3.cpp` exists, a new patch is needed. If Qwen3.5 uses the Qwen3MoE backend (`models/qwen3moe.cpp`), the existing qwen3moe patch applies.

### Mitigation

If a new per-arch patch is needed, follow the existing M4 patch pattern: gate tensor iteration on `nks_il_start`/`nks_il_end`, gate embedding/output creation on `nks_has_token_embd`/`nks_has_lm_head`, and gate graph embedding bypass on `tok_embd == nullptr`. The per-arch patch should be minimal—typically 20-40 lines.

### Alternatives Considered

- Ignoring Qwen3.5 and switching to a known-Llama small GGUF: Accepted as fallback. If Qwen3.5 patching is unexpectedly complex, use a LLaMA-3.2-3B GGUF which is already proven with existing patches.
