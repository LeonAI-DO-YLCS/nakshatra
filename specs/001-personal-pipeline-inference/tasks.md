# Tasks: Nakshatra Personal Distributed Pipeline Inference

**Feature**: 001-personal-pipeline-inference
**Input**: Design documents from `/specs/001-personal-pipeline-inference/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/worker-protocol.md, contracts/transport-interface.md, quickstart.md, .specify/memory/constitution.md

**Tests**: Not requested. Verification is via manual evidence review against saved logs under `docs/terminal-execution/`.

**Organization**: Tasks grouped by implementation phase. Each phase maps to one user story from spec.md. Phases must execute sequentially due to gate dependencies (P1 blocks P2, P2 blocks P3, P3 blocks P4, P4 blocks P5).

**Hard Constraints**:
- No MTP implementation. No speculative decoding. No target Qwen3.6 27B execution.
- No Sthambha, Prithvi, registry, identity, marketplace, tokenomics, voice, gateway, or OpenAI-compatible API scope.
- Every shell task saves full output under `docs/terminal-execution/`. Terminal shows only PASS/FAIL, one-line reason, and log path.
- Keep `~/LeonAI_DO/dev/llama.cpp` clean. Patch only `~/LeonAI_DO/dev/llama.cpp-nakshatra`. Build only inside that worktree.
- Do not log secrets (ngrok tokens, Hugging Face tokens, Kaggle secrets, credentials).

## Format: `[ID] [P?] [Story?] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: Which user story this task belongs to (e.g., US1, US2, US3, US4). Setup phase tasks have no story label.
- Include exact file paths in descriptions.

---

## Phase 1: Setup / Local Environment Gates

**Purpose**: Inspect existing code, verify CUDA, create patched build, slice model, start workers — all gates that must pass before P1 chain execution.

**Artifacts**: `docs/terminal-execution/002-nvcc-check.log` through `docs/terminal-execution/015-validate-cluster.log` plus `docs/terminal-execution/005-model-vars.env` and `docs/terminal-execution/003-base-commit.txt`.

**Blocking**: No user story phase can begin until this phase passes.

### Setup — Code Inspection & Verification (read-only, no file changes)

- [x] T001 Create `docs/terminal-execution/` output directory in project root
  - **Context:** All shell steps in this feature must save full output under this directory (constitution VI, FR-019). The directory does not exist yet and must be created before any other task.
  - **Execution Steps:**
    1. Run: `mkdir -p ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution`
    2. Verify: `ls -d ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution` exits 0.
  - **Handling/Constraints:** If the directory already exists, the command succeeds silently — this is expected.
  - **Acceptance Criteria:** `docs/terminal-execution/` exists as a directory under the Nakshatra repo root.

- [x] T002 [P] Verify nvcc and CUDA toolkit availability
- [x] T003 [P] Inspect existing Nakshatra source files and M4 patch files (read-only audit)
- [x] T004 [P] Determine whether Qwen3.5 architecture needs a new llama.cpp model-backend patch
- [x] T005 [P] Verify quickstart.md shell snippets for mechanical correctness
  - **Context:** `specs/001-personal-pipeline-inference/quickstart.md` contains 14 shell code blocks. Before any execution, each snippet must be checked for: variable references resolving correctly, file paths existing or being created in prior steps, no missing dependencies between commands, correct redirect operators (`&>` for stderr+stdout), and no commands that would hang indefinitely.
  - **Execution Steps:**
    1. Read `specs/001-personal-pipeline-inference/quickstart.md` fully.
    2. For each code block (steps 1–14), trace every variable reference backward to its definition. Flag any undefined variable.
    3. For step 9 (worker start), verify: `${p:3:4}` bash substring expansion works for ports 5530/5531/5532; the `grep -q 'listening on'` pattern matches actual worker.py startup output; PID files are saved to `/tmp/nakshatra-w*.pid`; cleanup uses `lsof -ti:PORT | xargs -r kill -9`.
    4. For step 12 (idempotency test script), verify: `sys.path.insert(0, PROJ)` resolves correctly; `scripts.nakshatra_pb2` and `scripts.nakshatra_pb2_grpc` import; `pb.HiddenState(raw=..., n_tokens=...)` matches actual proto definition; `pb.InfoRequest()` usage is correct.
    5. For steps with `python3` inline scripts (steps 5, 6, 12), verify each one is syntactically valid: `python3 -c "..."` can be checked with `python3 -c "import ast; ast.parse(open('...').read())"`-equivalent logic.
    6. Document all findings — corrections needed, assumptions to verify — in `docs/terminal-execution/005-quickstart-review.md`.
  - **Handling/Constraints:** Read-only. Do not execute any snippet. Do not run workers or builds. Only verify syntax, paths, variable resolution, saved-log redirection, and PASS/FAIL consistency. Quickstart step numbers and log filenames do NOT need to match task IDs — verify mechanical correctness only, not filename-to-task-ID mapping. If a snippet references a file created by a prior snippet, verify the prior snippet actually creates it.
  - **Acceptance Criteria:** `docs/terminal-execution/005-quickstart-review.md` exists listing: total snippets checked, any mechanical issues found per snippet, and a final PASS/FAIL recommendation for quickstart correctness.

### Setup — Patched Build & Model Preparation (sequential, must follow T001–T005)

- [x] T006 Record upstream llama.cpp base commit and create patched git worktree
  - **Context:** The patched build must live in a separate git worktree to keep the clean upstream checkout untouched (FR-002, constitution XI). The base commit must be recorded before patching.
  - **Execution Steps:**
    1. `cd ~/LeonAI_DO/dev/llama.cpp && git rev-parse HEAD > ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/003-base-commit.txt`
    2. Set `BASE=$(cat ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/003-base-commit.txt)`. Verify BASE is a 40-char hex string.
    3. Clean up any prior worktree and create the new one. Redirect ALL output: `{ git worktree remove ../llama.cpp-nakshatra 2>/dev/null; rm -rf ../llama.cpp-nakshatra; git worktree add ../llama.cpp-nakshatra "$BASE"; } &> ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/006-worktree.log`
    4. Verify: `ls -d ~/LeonAI_DO/dev/llama.cpp-nakshatra/.git` — should exist (a `.git` file, not directory, typical for worktrees).
    5. Print: `PASS: worktree created at ~/LeonAI_DO/dev/llama.cpp-nakshatra` or FAIL with reason.
    6. Print: `Log: docs/terminal-execution/006-worktree.log`
    7. Print: `Base commit: docs/terminal-execution/003-base-commit.txt`
  - **Handling/Constraints:** Do NOT patch `~/LeonAI_DO/dev/llama.cpp`. All patching goes to `~/LeonAI_DO/dev/llama.cpp-nakshatra` only. If worktree creation fails, halt and report error.
  - **Acceptance Criteria:** `docs/terminal-execution/003-base-commit.txt` contains a 40-char hex SHA. `docs/terminal-execution/006-worktree.log` contains the worktree creation output. `~/LeonAI_DO/dev/llama.cpp-nakshatra/` exists as a git worktree. `~/LeonAI_DO/dev/llama.cpp` is untouched.

- [x] T007 Apply M4 patches and copy worker daemon source to patched worktree
  - **Context:** The 7 M4 patches enable partial GGUF loading. The worker daemon C++ source must be copied and registered in the CMake build (research.md §2). All changes go to the worktree only.
  - **Execution Steps:**
    1. `cd ~/LeonAI_DO/dev/llama.cpp-nakshatra`
    2. Apply each patch: `for p in ~/LeonAI_DO/dev/nakshatra/experiments/v0.0/m4_patches/*.patch; do echo "patching: $(basename $p)" && patch -p1 < "$p"; done`. Save combined output to `~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/007-patches.log`.
    3. Verify all 7 patches applied: `grep -c '^patching:' ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/007-patches.log` should be 7.
    4. Copy daemon: `mkdir -p examples/nakshatra-spike && cp ~/LeonAI_DO/dev/nakshatra/experiments/v0.0/worker_daemon.cpp examples/nakshatra-spike/`
    5. Create `examples/nakshatra-spike/CMakeLists.txt` per quickstart step 4 template (first 7 lines of the heredoc).
    6. Register subdirectory: `grep -q 'nakshatra-spike' examples/CMakeLists.txt || echo 'add_subdirectory(nakshatra-spike)' >> examples/CMakeLists.txt`
    7. Print: `PASS: all 7 patches applied and daemon source staged` or FAIL with patch count.
    8. Print: `Log: docs/terminal-execution/007-patches.log`
  - **Handling/Constraints:** If any patch fails to apply, halt immediately. The base commit may have drifted — check T004's recorded commit vs the actual worktree HEAD. Do NOT manually fix patch rejects — report the failure.
   - **Acceptance Criteria:** All 7 patches applied without rejects. `examples/nakshatra-spike/worker_daemon.cpp` exists. `examples/nakshatra-spike/CMakeLists.txt` exists. `examples/CMakeLists.txt` contains `add_subdirectory(nakshatra-spike)`.

- [x] T008 Build patched llama.cpp `llama-nakshatra-worker` binary in worktree
  - **Context:** The patched C++ daemon must compile with CUDA support. Build output goes to `~/LeonAI_DO/dev/llama.cpp-nakshatra/build-nakshatra-local/`. The binary path is `~/LeonAI_DO/dev/llama.cpp-nakshatra/build-nakshatra-local/bin/llama-nakshatra-worker`.
  - **Execution Steps:**
    1. Set CUDA env: `export PATH=/usr/local/cuda/bin:$PATH && export CUDA_HOME=/usr/local/cuda`
    2. `cd ~/LeonAI_DO/dev/llama.cpp-nakshatra && mkdir -p build-nakshatra-local && cd build-nakshatra-local`
    3. Configure: `cmake -DGGML_CUDA=ON .. 2>&1`
    4. Build: `cmake --build . --target llama-nakshatra-worker -j 2>&1`
    5. Redirect ALL output (steps 1–4) to `~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/008-build-patched.log`.
    6. Post-check: `BIN=~/LeonAI_DO/dev/llama.cpp-nakshatra/build-nakshatra-local/bin/llama-nakshatra-worker`. Check `[ -x "$BIN" ]`.
    7. Print: `PASS: binary built and executable` or `FAIL: binary not found or not executable — check docs/terminal-execution/008-build-patched.log`.
  - **Handling/Constraints:** If CMake fails silently (no CUDA found), the binary may build as CPU-only. Verify `cmake` output contains "CUDA" in found toolchains. If not, nvcc is missing from PATH — halt and fix PATH before rebuilding.
  - **Acceptance Criteria:** `~/LeonAI_DO/dev/llama.cpp-nakshatra/build-nakshatra-local/bin/llama-nakshatra-worker` exists and is executable. `docs/terminal-execution/008-build-patched.log` contains the full build output.

- [x] T009 Inspect model GGUF metadata and save variables to env file
  - **Context:** The model's architecture, block count, hidden size, and vocab size must be extracted from GGUF metadata before slicing. These values drive slice boundaries and cluster YAML generation.
  - **Execution Steps:**
    1. Set `MODEL_PATH="$HOME/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf"`
    2. Run the Python inspection script from quickstart step 5. Save output to `docs/terminal-execution/005-model-vars.env`.
    3. Verify the env file contains all four variables: `MODEL_ARCH`, `MODEL_BLOCKS`, `MODEL_HIDDEN`, `MODEL_VOCAB`.
    4. Source the env file: `source docs/terminal-execution/005-model-vars.env` and verify each variable is non-empty.
    5. Save a human-readable summary to `docs/terminal-execution/009-model-summary.md`: architecture, block count, hidden size, vocab size, model file path, file size.
    6. **Split justification** (Constitution XVI — weighted layer splitting): Document the layer split strategy in `docs/terminal-execution/009-model-summary.md`:
       - Compute `K1=MODEL_BLOCKS/3` and `K2=2*MODEL_BLOCKS/3` (equal thirds).
       - For each slice, compute estimated weight size: `(layer_end - layer_start) / MODEL_BLOCKS * full_model_file_size`. Add embedding size (~hidden_size * vocab_size * 2 bytes) for w0; add output head size (~hidden_size * vocab_size * 2 bytes) for w2.
       - State: "Equal thirds is used as a TEMPORARY local-only 3-worker smoke split. This is acceptable because all 3 workers run on the same local GPU (RTX 4090, 16 GB VRAM) and the full model fits in memory. For Kaggle dual-GPU (T032), the split is 2 workers only (GPU 0 middle, GPU 1 final), which is specified separately per FR-026. Memory headroom for Kaggle is validated in T014a and T033."
       - If `MODEL_BLOCKS` is not divisible by 3, document the rounding and verify no layer is lost.
    7. Print: `PASS: model variables saved (arch=$MODEL_ARCH, blocks=$MODEL_BLOCKS, hidden=$MODEL_HIDDEN)` or FAIL with reason.
  - **Handling/Constraints:** The GGUF reader from `~/LeonAI_DO/dev/llama.cpp/gguf-py` must be importable. If the GGUF file is missing at the expected path, halt and ask. If `block_count` field has a different key name, adapt the Python script and document the actual key name.
  - **Acceptance Criteria:** `docs/terminal-execution/005-model-vars.env` is sourceable and contains valid `MODEL_ARCH`, `MODEL_BLOCKS`, `MODEL_HIDDEN`, `MODEL_VOCAB` variables. `docs/terminal-execution/009-model-summary.md` exists.

- [x] T010 Run full-model baseline with `llama-server` (no-thinking mode)
  - **Context:** The baseline proves what the correct next-token output should be before any distributed inference is attempted (FR-015, FR-016, FR-017). Uses `llama-server` with reasoning disabled to prevent Qwen3.5 thinking mode from changing the first token (research.md §4).
  - **Execution Steps:**
    1. Source model vars and set MODEL_PATH.
    2. Save request JSON to `docs/terminal-execution/010-baseline-request.json`: `{"messages":[{"role":"user","content":"The capital of France is"}],"max_tokens":1,"temperature":0,"chat_template_kwargs":{"enable_thinking":false}}`
    3. Start `llama-server` in background from `~/LeonAI_DO/dev/llama.cpp/build-cuda-local/bin/llama-server` with `--model "$MODEL_PATH" --ctx-size 256 --host 127.0.0.1 --port 8080 --reasoning off --chat-template chatml`. Redirect stderr+stdout to `docs/terminal-execution/010-baseline-server.log`.
    4. Wait 5 seconds for model loading: `sleep 5`. Verify server is listening: `curl -s http://127.0.0.1:8080/health` returns HTTP 200.
    5. Send request: `curl -s http://127.0.0.1:8080/v1/chat/completions -H "Content-Type: application/json" -d @docs/terminal-execution/010-baseline-request.json > docs/terminal-execution/010-baseline-response.json`
    6. Kill server: `kill $SERVER_PID 2>/dev/null`
    7. Extract evidence: run the Python extraction script from quickstart step 6 to parse response JSON and write token text, model name, finish reason to `docs/terminal-execution/010-baseline-evidence.txt`.
    8. Verify: `docs/terminal-execution/010-baseline-response.json` is non-empty and valid JSON.
    9. Print: `PASS: baseline token captured — evidence at docs/terminal-execution/010-baseline-evidence.txt` or FAIL.
  - **Handling/Constraints:** The `llama-server` from the CLEAN build is used (not the patched one). If `llama-server` binary not found at `~/LeonAI_DO/dev/llama.cpp/build-cuda-local/bin/llama-server`, halt and verify the clean CUDA build exists. Do NOT use the patched build for baseline.
  - **Acceptance Criteria:** All four files exist: `010-baseline-request.json`, `010-baseline-response.json`, `010-baseline-evidence.txt`, `010-baseline-server.log`. `010-baseline-response.json` contains a valid chat completion with `choices[0].message.content` non-empty.

- [x] T011 Document accepted baseline token-ID extraction method for SC-002 acceptance
  - **Context:** SC-002 requires exact token ID match between distributed chain and baseline. The `llama-server` `/v1/chat/completions` endpoint returns token TEXT, not token IDs. A token-ID extraction method must be validated BEFORE P1 chain comparison can declare SC-002 passed. This is a blocking gate — SC-002 remains NO-GO until an accepted extraction method produces the baseline token ID.
  - **Execution Steps:**
    1. Research available token-ID extraction methods for `llama-server`:
       - Option A: Add `"logprobs": true, "top_logprobs": 1` to the request JSON. The response `choices[0].logprobs.content[0].top_logprobs` may include `token` (string) and a numeric token ID field.
       - Option B: Use the `/tokenize` endpoint: `curl -s http://127.0.0.1:8080/tokenize -d '{"content":"<token_text>"}'` to get the token ID.
       - Option C: Use `llama-cpp-python` locally to load the model GGUF's tokenizer, encode the token text from the baseline response, and extract the token ID.
    2. Try Options A–C in order. For each, document: the exact request/command, the raw response, whether a numeric token ID was extracted, and any limitations.
    3. Select the first method that produces a verifiable numeric token ID. Do NOT settle for token text only.
    4. Save the accepted method, the exact command, the extracted token ID, and the evidence to `docs/terminal-execution/011-baseline-tokenid-method.md`.
    5. Print: `PASS: baseline token-ID extraction method produces token ID N` or `FAIL: no method produced a token ID — SC-002 BLOCKED`.
  - **Handling/Constraints:** This is a blocking gate. If no method produces a numeric token ID after exhausting Options A–C, SC-002 is BLOCKED. Do not proceed to P1 chain comparison with only token text — the constitution requires exact token ID match (FR-017). Document every attempt clearly.
  - **Acceptance Criteria:** `docs/terminal-execution/011-baseline-tokenid-method.md` exists with: (a) the chosen method, (b) the exact request/command that produces a numeric token ID, (c) the extracted token ID value, (d) the token text it corresponds to, (e) the SC-002 readiness status. If FAIL, SC-002 is explicitly BLOCKED with documented reasons.

- [x] T012 Create model slices (partial GGUFs) for 3-worker chain
  - **Context:** The full GGUF model must be split into contiguous layer ranges for first (w0), middle (w1), and last (w2) workers. Uses `experiments/v0.0/partial_gguf.py` with appropriate flags per role (research.md §3).
  - **Execution Steps:**
    1. Source model vars: `source docs/terminal-execution/005-model-vars.env`. Set `K1=$((MODEL_BLOCKS/3))` and `K2=$((2*MODEL_BLOCKS/3))`.
    2. Create slice dir: `mkdir -p /tmp/nakshatra-slices`
    3. Generate w0 (first, needs token embedding): `python3 experiments/v0.0/partial_gguf.py "$MODEL_PATH" /tmp/nakshatra-slices/w0.gguf --start 0 --end $K1 --keep-token-embd &> docs/terminal-execution/012-slice-w0.log`
    4. Generate w1 (middle, no embd or head): `python3 experiments/v0.0/partial_gguf.py "$MODEL_PATH" /tmp/nakshatra-slices/w1.gguf --start $K1 --end $K2 &> docs/terminal-execution/012-slice-w1.log`
    5. Generate w2 (last, needs output head): `python3 experiments/v0.0/partial_gguf.py "$MODEL_PATH" /tmp/nakshatra-slices/w2.gguf --start $K2 --end $MODEL_BLOCKS --keep-output &> docs/terminal-execution/012-slice-w2.log`
    6. Verify each slice exists and is non-empty: `[ -s /tmp/nakshatra-slices/w0.gguf ]` etc.
    7. Print: `PASS: all 3 slices created` with each file size, or FAIL listing missing slices.
    8. Check slice log for tied-embedding warnings: `grep -i 'tied\|shared.*embd' docs/terminal-execution/012-slice-w*.log`. If tied embeddings found, note in output that `--keep-token-embd` may also be needed on w2.
  - **Handling/Constraints:** If `partial_gguf.py` fails with an architecture error (e.g., unknown tensor names), this confirms T004's finding that a new per-arch patch is needed. Halt and report — do not proceed to worker start without valid slices.
  - **Acceptance Criteria:** Three `.gguf` files exist under `/tmp/nakshatra-slices/`: `w0.gguf`, `w1.gguf`, `w2.gguf`. Each is non-empty. Layer ranges form contiguous partition `[0, MODEL_BLOCKS)` with no gaps.

- [x] T013 Write cluster YAML configuration file
  - **Context:** The cluster YAML defines model metadata, worker endpoints, layer ranges, sub-GGUF paths, and modes. This is the single config file parsed by `validate_cluster.py` and `client.py`.
  - **Execution Steps:**
    1. Source model vars and compute K1, K2.
    2. Write `scripts/cluster_small_local.yaml` using the heredoc from quickstart step 8. All 3 workers use `address: "127.0.0.1"` and ports 5530/5531/5532. Worker modes: first, middle, last.
    3. Verify YAML syntax: `python3 -c "import yaml; yaml.safe_load(open('scripts/cluster_small_local.yaml'))"` exits 0.
    4. Verify every layer range value matches the computed K1, K2, MODEL_BLOCKS from the env file.
    5. Print: `PASS: cluster YAML written` or FAIL.
  - **Handling/Constraints:** The YAML must use `$MODEL_HIDDEN` and `$MODEL_BLOCKS` from the env file. Do NOT hardcode values. `wire_dtype` must be `f32`.
  - **Acceptance Criteria:** `scripts/cluster_small_local.yaml` exists, parses as valid YAML, and contains 3 workers with contiguous layer ranges `[0,K1)`, `[K1,K2)`, `[K2,MODEL_BLOCKS)`.

- [ ] T014 Start all 3 workers in background with logs saved under `docs/terminal-execution/`
  - **Context:** Workers must run in background (nohup) so the terminal remains available for subsequent steps. Each worker's full output goes to a separate log file. Cleanup of stale processes precedes startup (quickstart step 9).
  - **Execution Steps:**
    1. Source model vars, compute K1, K2, set DAEMON path.
    2. Kill stale processes: `for p in 5530 5531 5532; do lsof -ti:$p 2>/dev/null | xargs -r kill -9; done; sleep 1`
    3. Start w0: `nohup python scripts/worker.py --port 5530 --sub-gguf /tmp/nakshatra-slices/w0.gguf --mode first --layer-start 0 --layer-end $K1 --model-id qwen35-4b-q8 --n-ctx 256 --daemon-bin "$DAEMON" > docs/terminal-execution/014-worker-w0.log 2>&1 &`. Save PID to `/tmp/nakshatra-w0.pid`.
    4. Start w1: `nohup python scripts/worker.py --port 5531 --sub-gguf /tmp/nakshatra-slices/w1.gguf --mode middle --layer-start $K1 --layer-end $K2 --model-id qwen35-4b-q8 --n-ctx 256 --daemon-bin "$DAEMON" > docs/terminal-execution/014-worker-w1.log 2>&1 &`. Save PID to `/tmp/nakshatra-w1.pid`.
    5. Start w2: `nohup python scripts/worker.py --port 5532 --sub-gguf /tmp/nakshatra-slices/w2.gguf --mode last --layer-start $K2 --layer-end $MODEL_BLOCKS --model-id qwen35-4b-q8 --n-ctx 256 --daemon-bin "$DAEMON" > docs/terminal-execution/014-worker-w2.log 2>&1 &`. Save PID to `/tmp/nakshatra-w2.pid`.
    6. Wait up to 20 seconds for readiness. Check each worker explicitly:
       - w0 (port 5530): poll `grep -q 'listening on' docs/terminal-execution/014-worker-w0.log`; after 20s, mark ready or FAIL.
       - w1 (port 5531): poll `grep -q 'listening on' docs/terminal-execution/014-worker-w1.log`; after 20s, mark ready or FAIL.
       - w2 (port 5532): poll `grep -q 'listening on' docs/terminal-execution/014-worker-w2.log`; after 20s, mark ready or FAIL.
    7. Print per-worker status: `w0 :5530 — ready|NOT ready`, `w1 :5531 — ready|NOT ready`, `w2 :5532 — ready|NOT ready`.
    8. Print overall: `PASS: all 3 workers ready` or `FAIL: N workers not ready`.
    9. Print log paths and cleanup command: `lsof -ti:5530,5531,5532 | xargs -r kill -9`
  - **Handling/Constraints:** If a worker fails to start, check its log for the specific error (port conflict, missing daemon binary, invalid GGUF, model architecture mismatch). Do NOT proceed unless all 3 workers are listening.
   - **Acceptance Criteria:** All 3 worker logs (`014-worker-w0.log`, `014-worker-w1.log`, `014-worker-w2.log`) exist. Each log contains `listening on :PORT` for its respective port. PID files exist at `/tmp/nakshatra-w*.pid`.

- [ ] T014a Model Memory Report — collect VRAM, slice sizes, KV-cache estimate, and memory headroom
  - **Context:** Constitution XII and FR-021 mandate that every model run reports model size, VRAM use, context length, layer count, hidden size, KV-cache estimate, and worker memory headroom. This task collects all of these after workers are loaded and running, before the cluster validation and P1 chain.
  - **Execution Steps:**
    1. Source model vars.
    2. Collect model file sizes: `du -b "$MODEL_PATH"` and `du -b /tmp/nakshatra-slices/w0.gguf /tmp/nakshatra-slices/w1.gguf /tmp/nakshatra-slices/w2.gguf` — save to `docs/terminal-execution/014a-model-memory-report.md`.
    3. Collect VRAM via nvidia-smi: `nvidia-smi --query-gpu=memory.total,memory.free,memory.used --format=csv,noheader,nounits` — append to report. If nvidia-smi is not available, note "nvidia-smi unavailable" and skip VRAM.
    4. Record context parameters: `n_ctx=256`, `MODEL_HIDDEN`, `MODEL_BLOCKS` from env file.
    5. Compute KV-cache estimate per worker: `2 (K+V) * n_ctx * hidden_size * n_layers_per_worker * 2 (bytes_per_element_fp16)`. For each slice: `n_layers = layer_end - layer_start`. Append per-worker KV cache to report.
    6. Compute activation buffer per step: `n_tokens * hidden_size * 4 (bytes_f32)` per activation crossing. Typically `1 * hidden_size * 4`. Append to report.
    7. Compute headroom: `vram_free_gb - kv_cache_gb - activation_buffer_gb`. If all 3 workers run on the same GPU, sum KV caches. Append headroom per worker and overall.
    8. Safety decision: if headroom > 1.0 GB, PASS. If headroom < 1.0 GB or nvidia-smi unavailable, WARN but do not block (local RTX 4090 has 16 GB, Qwen3.5 4B Q8 is ~4.7 GB full).
    9. Print: `PASS: memory report saved — headroom OK` or `WARN: memory report saved — headroom below 1 GB` with the log path.
    10. Print: `Report: docs/terminal-execution/014a-model-memory-report.md`
  - **Handling/Constraints:** If nvidia-smi is not available (e.g., running CPU-only or on a machine without NVIDIA drivers), document this and proceed with estimated values. The memory report is a documentation requirement, not a hard block — but it MUST exist per FR-021 and constitution XII.
  - **Acceptance Criteria:** `docs/terminal-execution/014a-model-memory-report.md` exists and contains at minimum: full model file size, per-slice file sizes, context length, layer count, hidden size, KV-cache estimate per worker, activation buffer estimate, VRAM values (or "nvidia-smi unavailable"), headroom per worker, and overall PASS/WARN safety decision.

- [ ] T015 Validate cluster configuration and worker reachability
  - **Context:** `validate_cluster.py` performs YAML schema validation, contiguous partition check, hidden_size consistency check, mode assignment check, and gRPC Info reachability for every worker. This is the final pre-P1 gate (research.md §1).
  - **Execution Steps:**
    1. Run: `python scripts/validate_cluster.py --config scripts/cluster_small_local.yaml &> docs/terminal-execution/015-validate-cluster.log`
    2. Check exit code: 0 = all checks passed, 1 = YAML error, 2 = unreachable worker, 3 = partition error.
    3. If exit code non-zero, read `015-validate-cluster.log` for the specific failure.
    4. Print: `PASS: cluster validated — partition contiguous, all workers reachable` or FAIL with exit code and reason.
  - **Handling/Constraints:** This task depends on T014 (workers must be running). If validation fails with code 2, verify worker processes are still alive with `ps aux | grep worker.py`.
  - **Acceptance Criteria:** `docs/terminal-execution/015-validate-cluster.log` exists. Exit code is 0. Log confirms all workers responded to Info RPC with valid layer ranges and consistent `hidden_size`.

- [ ] T016 Setup phase evidence review gate
  - **Context:** Before proceeding to P1, every setup task's evidence must be reviewed against constitution XIII (saved log, expected output, pass/fail, next step). T011 (token-ID extraction) may FAIL here while other setup tasks pass — this blocks SC-002 but not P1 chain execution. The P1→P2 gate (T019) enforces SC-002 before P2 begins. T014a (memory report) must be present per FR-021 and constitution XII.
  - **Execution Steps:**
    1. Open each log file from T001–T015 and T014a under `docs/terminal-execution/`.
    2. For each task, verify: (a) log file exists and is non-empty, (b) PASS/FAIL status is unambiguous, (c) any FAIL task is documented with root cause.
    3. Write review summary to `docs/terminal-execution/016-setup-review.md`: table of task→status→log path, any unresolved issues, and a GO/NO-GO decision for proceeding to Phase 2.
    4. If any infrastructure task (T002, T006–T015) FAILS without documented workaround: NO-GO. P1 chain cannot start.
    5. If T014a is MISSING or FAILS: NO-GO. FR-021 and constitution XII require the memory report before chain execution.
    6. If T011 FAILS (no token-ID extraction method): mark SC-002 as BLOCKED in the review. Infrastructure GO — P1 chain can run (T017), but T019 will remain NO-GO until T011 produces a token ID. T009 split justification must be present.
    7. If all infrastructure tasks PASS: GO (with or without T011). State "Setup phase complete. Proceed to Phase 2 (P1)."
  - **Handling/Constraints:** Do not proceed to Phase 2 (T017) unless T016 is GO or GO-with-T011-blocked. If a build/slice/worker/memory-report task FAILS, P1 chain execution is pointless.
  - **Acceptance Criteria:** `docs/terminal-execution/016-setup-review.md` exists with a GO/NO-GO decision and per-task status table, including explicit SC-002 readiness note from T011 and memory report presence from T014a.

**Checkpoint**: All 17 setup tasks complete with saved logs. Workers running on localhost. Memory report saved. Ready for P1 chain execution.

**Note**: P1 acceptance gates on SC-002 (exact token ID match), not on token-text comparison. If T011 cannot extract a baseline token ID, SC-002 is BLOCKED and P1→P2 transition requires returning to T011.

---

## Phase 2: P1 — Forward-only Localhost Chain & Baseline Comparison (US1)

**Goal**: Execute one next-token inference step through the 3-worker `Forward` RPC chain and compare the output to the full-model baseline. Proves end-to-end pipeline correctness on localhost (spec US1, FR-014, FR-015, FR-017).

**Independent Test**: Run `client.py` with the cluster YAML, capture the distributed chain output, and verify the selected token matches the full-model baseline token. All output saved under `docs/terminal-execution/`.

**Prerequisites**: Phase 1 GO decision (T016). All 3 workers running. Cluster validated. Note: T011 token-ID extraction may be blocked — P1 chain can still execute (T017), but SC-002 acceptance and P2 transition require T011 resolution (enforced by T019).

### P1 — Implementation

- [ ] T017 [US1] Run distributed `Forward` chain via `scripts/client.py`
  - **Context:** The chain client sends token IDs to worker 0, hidden states through worker 1, and receives the selected next token from worker 2. This is the first execution of the distributed inference path (spec US1 acceptance scenarios 1–3).
  - **Execution Steps:**
    1. Source model vars: `source docs/terminal-execution/005-model-vars.env`
    2. Set `MODEL_PATH="$HOME/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf"`
    3. Run: `python scripts/client.py --config scripts/cluster_small_local.yaml --model-path "$MODEL_PATH" --prompt "The capital of France is" --max-tokens 1 &> docs/terminal-execution/017-chain-localhost.log`
    4. Check exit code. If non-zero, read the log for the error.
    5. Extract chain output metrics from the log: token ID (if logged), generation speed, any diagnostic hashes.
    6. Print: `PASS: chain completed (exit code 0)` or `FAIL: chain failed (exit code $RC) — see docs/terminal-execution/017-chain-localhost.log`
  - **Handling/Constraints:** The prompt MUST exactly match the baseline prompt ("The capital of France is"). Temperature is 0 (greedy). Max tokens is 1. The client.py may log the token ID in different formats — check for `TOPTOKS_CHAIN`, `selected_token`, `generated`, or similar keywords in the log.
   - **Acceptance Criteria:** `docs/terminal-execution/017-chain-localhost.log` exists. Exit code is 0. The log contains evidence of a completed chain walk (e.g., worker handoff output, final token, or generation speed).

- [ ] T017a [US1] Create worker-chain diagnostics artifact for SC-006 and FR-013
  - **Context:** SC-006 requires "at least one diagnostic record per worker-chain step includes enough information to identify token ID, activation, selected token or logits, KV-position, layer-range, or step_id mismatch." FR-013 mandates debug hashes/checksums. If the chain log from T017 already contains this evidence, the task verifies it. If the log lacks sufficient diagnostics, the task creates a supplement using available data from the chain log and worker Info responses.
  - **Execution Steps:**
    1. Inspect `docs/terminal-execution/017-chain-localhost.log` for diagnostic evidence. Check for presence of: session_id, step_id, worker identity or layer range, start_pos, keep_kv flag, input payload info (token IDs or input hash), output payload info (hidden state hash or selected token ID), dtype, shape.
    2. If all required diagnostics are present in the chain log: document this in `docs/terminal-execution/017a-chain-diagnostics.md` — list each diagnostic field, its value, and the line number where it appears. State "PASS: chain log contains required diagnostics per SC-006."
    3. If any required diagnostic is missing: create a supplement in `docs/terminal-execution/017a-chain-diagnostics.md`. From the chain log and worker Info responses (from T015 validation log), extract at minimum:
       - session_id: generate a UUID for this chain run (or extract if client.py logged one)
       - step_id: "001" (single step)
       - worker layer ranges: from cluster YAML or T015 log
       - start_pos: 0 (first step)
       - keep_kv: false (single-step chain)
       - input payload: token IDs from the prompt (extract from chain log or tokenize separately) + SHA-256 hash
       - output payload: selected token ID (from chain log) + SHA-256 hash of the raw output bytes if available
    4. If a small diagnostic script is needed to compute hashes or extract missing data, save it to `docs/terminal-execution/017a-diagnostics-helper.py` as a temporary execution artifact (not permanent code). Its output goes to `docs/terminal-execution/017a-diagnostics-output.log`.
    5. Print: `PASS: diagnostics artifact saved` or `FAIL: diagnostics incomplete — see docs/terminal-execution/017a-chain-diagnostics.md`
  - **Handling/Constraints:** This task does NOT require permanent code changes. Any helper script is a single-use execution artifact saved under `docs/terminal-execution/`. If the chain log from T017 is empty or the chain failed, T017a cannot proceed — fix T017 first.
  - **Acceptance Criteria:** `docs/terminal-execution/017a-chain-diagnostics.md` exists and contains at minimum: session_id, step_id, worker layer range for each of 3 workers, start_pos, keep_kv, token ID or input hash of the payload sent to worker 0, selected token ID from worker 2 (or output hash), and an explicit statement that SC-006 evidence is satisfied.

- [ ] T018 [US1] Compare distributed chain output to full-model baseline
  - **Context:** The correctness rule (FR-017): distributed chain's selected next-token ID MUST match the baseline's selected next-token ID. SC-002 gates on exact token ID match. Token-text comparison is advisory evidence only — it does NOT satisfy SC-002. SC-003 (logit-based top-1 token match) is NOT TESTABLE with the current Forward RPC because the last worker returns only the selected token ID, not logits (per `worker-protocol.md` line 63 and `ForwardResponse.hidden_out` format).
  - **Execution Steps:**
    1. Extract distributed chain token: `grep -i 'TOPTOKS_CHAIN\|selected.token\|top.*token\|generated' docs/terminal-execution/017-chain-localhost.log`
    2. Extract baseline token text from `docs/terminal-execution/010-baseline-evidence.txt`.
    3. Verify T017a diagnostics exist: `docs/terminal-execution/017a-chain-diagnostics.md` must be present. If missing, halt — return to T017a.
    4. Check T011 result: if `docs/terminal-execution/011-baseline-tokenid-method.md` contains a numeric token ID, extract it and compare against the distributed chain's token ID. Record exact match/mismatch with both ID values.
    5. If T011 FAILED (no token ID method found): record the baseline token TEXT and distributed chain token TEXT as advisory evidence. SC-002 is BLOCKED. T019 must be NO-GO.
    6. If T011 PASSED and token IDs match: SC-002 PASS.
    7. Record SC-003 status: "NOT TESTABLE — Forward RPC returns only selected token ID, not logits. SC-003 requires logit-level output which is not available from Forward RPC per the worker protocol contract."
    8. Write comparison to `docs/terminal-execution/018-chain-vs-baseline.md` with: token ID from both sides (if available), token text from both sides, SC-002 status (PASS or BLOCKED), SC-003 status (NOT TESTABLE with explicit reason), and root cause analysis if mismatch.
    9. Print: `PASS: chain token ID N matches baseline token ID N — SC-002 PASS, SC-003 NOT TESTABLE` or appropriate FAIL/BLOCKED message.
  - **Handling/Constraints:** Token-text match alone is NOT sufficient for SC-002. If T011 could not extract a token ID, SC-002 is BLOCKED regardless of token text equivalence. SC-003 is documented as NOT TESTABLE with the current Forward RPC — this is an expected limitation, not a failure. If the chain produces a DIFFERENT token than baseline, save full diagnostics.
  - **Acceptance Criteria:** `docs/terminal-execution/018-chain-vs-baseline.md` exists with explicit SC-002 status, explicit SC-003 status (NOT TESTABLE with reason), and diagnostics reference to T017a. If T011 FAILED, SC-002 is BLOCKED. If T011 PASSED, SC-002 is PASS only when token IDs match exactly.

- [ ] T019 [US1] P1 evidence review gate
  - **Context:** Review all P1 evidence per constitution XIII before proceeding to P2. The P1→P2 gate is ONLY open when (a) T017 chain completed end-to-end, (b) T017a diagnostics saved per SC-006, AND (c) T018 records SC-002 PASS by exact token ID match. If T011 failed to produce a token ID, SC-002 is BLOCKED and P2 MUST NOT begin.
  - **Execution Steps:**
    1. Review `docs/terminal-execution/017-chain-localhost.log` — confirm the chain completed end-to-end (worker 0→1→2 handoff visible, exit code 0).
    2. Review `docs/terminal-execution/017a-chain-diagnostics.md` — confirm SC-006 diagnostic evidence is present and complete.
    3. Review `docs/terminal-execution/018-chain-vs-baseline.md` — confirm SC-002 status is explicitly PASS (token IDs match exactly), not BLOCKED. Confirm SC-003 is documented as NOT TESTABLE.
    4. If SC-002 is BLOCKED (T011 failed or token IDs don't match): T019 is NO-GO. Document the blocker. P2 idempotency validation MUST NOT begin.
    5. If SC-002 is PASS: T019 is GO. State "P1 complete with exact token ID match. SC-003 deferred (Forward RPC limitation). Proceed to Phase 3 (P2)."
    6. Write review to `docs/terminal-execution/019-p1-review.md`: exact command used, SC-002 status with token ID values, SC-003 note, SC-006 status, GO/NO-GO for P2, and blocker description if NO-GO.
  - **Handling/Constraints:** P2 must NOT begin unless this review is GO. NO-GO means: return to T011 to find a working token-ID extraction method, then re-run T017/T017a/T018/T019. Token-text match alone is never sufficient for GO. T017a diagnostics must be present.
  - **Acceptance Criteria:** `docs/terminal-execution/019-p1-review.md` exists. GO is only set when T017 exit code 0 AND T017a diagnostics present AND T018 SC-002 is explicitly PASS. If SC-002 is BLOCKED, review is NO-GO with documented blocker.

**Checkpoint**: P1 complete when T019 is GO (exact token ID match, SC-002 PASS). If T019 is NO-GO, return to T011. Ready for P2 idempotency validation only after SC-002 PASS.

---

## Phase 3: P2 — Non-MTP Inference Stream Idempotency Validation (US2)

**Goal**: Prove that repeated worker requests with the same `(session_id, step_id)` return a cached result without mutating state twice. Exercises the existing `Inference` RPC and `_idem_cache` in `worker.py` (spec US2, FR-011, FR-012, SC-007).

**Independent Test**: Send an `InferenceStep` to a worker via the Inference bidi stream with `session_id` and `step_id`. Send the same step again. Verify the second response is byte-identical to the first (cached, no daemon re-call).

**Prerequisites**: Phase 2 GO decision. All 3 workers still running from T014.

### P2 — Implementation

- [ ] T020 [US2] Validate P2 idempotency diagnostic script against actual `proto/nakshatra.proto` and `scripts/worker.py` behavior, and select the valid payload type
  - **Context:** The quickstart.md step 12 drafts a Python diagnostic script that sends an `InferenceStep` with a `hidden_state` payload. This payload may be invalid (zero hidden_state fails daemon CMD_EMBD_DECODE). T020 must verify the script against actual proto/stubs AND determine which payload type (token_ids or hidden_state) will work with the running worker. This decision feeds directly into T021 — T021 must not execute until a valid payload is selected.
  - **Execution Steps:**
    1. Read `proto/nakshatra.proto` — locate the `InferenceStep` message definition. Record exact field names: `session_id`, `step_id`, `prefix_length`, and the `oneof payload` options (`token_ids`, `hidden_state`, `logits`, `error`). Record the exact `HiddenState` message fields (`raw`, `n_tokens`) and `TokenIds` message fields (`ids` repeated int32).
    2. Read `scripts/nakshatra_pb2.py` (generated protobuf stubs) — verify the Python class names and field accessors match the proto. Record the exact importable names: `InferenceStep`, `HiddenState`, `TokenIds`, `InfoRequest`, `InfoResponse`.
    3. Read `scripts/nakshatra_pb2_grpc.py` — verify the `NakshatraStub` class exists and has an `Inference` method returning a callable taking an iterator.
    4. Read `scripts/worker.py` lines 339–520 (Inference handler) — trace: (a) `_idem_get` called BEFORE daemon interaction, (b) cache hit yields cached `pb.InferenceStep` directly, (c) cache miss calls daemon via `CMD_TOKEN_DECODE` (token_ids payload) or `CMD_EMBD_DECODE` (hidden_state payload), (d) `_idem_put` after daemon call, (e) `first_step` flag advanced on cache hit.
    5. **Determine valid payload type**: Worker 0 is mode=first and accepts token_ids. The quickstart draft uses a zero-filled `hidden_state` payload — this may fail CMD_EMBD_DECODE in the daemon. Read the daemon source (`experiments/v0.0/worker_daemon.cpp`) to check if CMD_EMBD_DECODE validates hidden_state content. Decision logic:
       - If daemon CMD_EMBD_DECODE accepts zero-filled hidden_state: `hidden_state` payload is valid. Use `n_tokens=1`, `raw` of size `1 * hidden_size * 4` (all zeros).
       - If daemon rejects zero hidden_state: use `token_ids` payload. Use a single token ID = 1 (typically BOS, valid in most vocabs). This calls CMD_TOKEN_DECODE on worker 0, which is the standard first-worker path.
    6. Document: the selected payload type, the exact payload construction code, whether the quickstart draft needs correction, and the reasoning. Save to `docs/terminal-execution/020-idempotency-script-review.md`.
    7. Print: `PASS: P2 script validated — payload type: <type>` or FAIL with reason.
  - **Handling/Constraints:** Do NOT run the script yet. This is a READ, VERIFY, and DECIDE task. The payload type decision is binding — T021 will use exactly the payload documented here. If neither payload type can work (daemon rejects both), document the specific rejection reasons and mark T020 FAIL — P2 is blocked.
  - **Acceptance Criteria:** `docs/terminal-execution/020-idempotency-script-review.md` exists listing: proto field verification, stub import verification, worker handler logic trace, daemon payload analysis, selected payload type with construction code, and any required script corrections.

- [ ] T021 [US2] Run P2 idempotency validation diagnostic using the payload selected in T020
  - **Context:** Execute the corrected diagnostic script using the validated payload type from T020 against worker 0. Proves FR-012 (cached replay) and SC-007 (repeated request returns cached result).
  - **Execution Steps:**
    1. Read `docs/terminal-execution/020-idempotency-script-review.md` — note the selected payload type (token_ids or hidden_state) and exact construction code.
    2. Write the final diagnostic script to `docs/terminal-execution/021-idempotency-test.py` using the selected payload type and the proto/stubs imports verified in T020.
       - If payload = `token_ids`: construct `pb.InferenceStep(session_id=..., step_id=..., token_ids=pb.TokenIds(ids=[1]), prefix_length=0)`.
       - If payload = `hidden_state`: construct `pb.InferenceStep(session_id=..., step_id=..., hidden_state=pb.HiddenState(raw=bytes(n_embd*4), n_tokens=1), prefix_length=0)`.
       - In both cases: send step once, receive response, send SAME step again, verify responses are byte-identical via `SerializeToString()` comparison.
    3. Ensure worker 0 is still running: `lsof -ti:5530` should return a PID.
    4. Source model vars.
    5. Run: `python3 docs/terminal-execution/021-idempotency-test.py &> docs/terminal-execution/021-idempotency-result.log`
    6. Verify result log contains `PASS: idempotency cache works — identical responses`.
    7. Print: `PASS: idempotency validated — cached response identical` or FAIL with reason.
  - **Handling/Constraints:** The script targets worker 0 (port 5530). If the payload type selected in T020 fails (daemon error), first confirm the worker is running and the model loaded. If the daemon rejects the token ID (out of vocab), try token ID 0 (unknown/padding, commonly valid). If still failing, escalate: document the daemon error, capture the daemon log, and mark T021 FAIL. Do NOT guess another payload type — return to T020.
  - **Acceptance Criteria:** `docs/terminal-execution/021-idempotency-result.log` exists and contains `PASS: idempotency cache works`. The script file `docs/terminal-execution/021-idempotency-test.py` is saved as evidence.

- [ ] T022 [US2] P2 evidence review gate
  - **Context:** Review P2 evidence per constitution XIII. Confirm idempotency validation passed before proceeding to rollback (P3).
  - **Execution Steps:**
    1. Review `docs/terminal-execution/021-idempotency-result.log` — confirm the PASS line and byte-identical response sizes.
    2. Verify the diagnostic script source is saved at `docs/terminal-execution/021-idempotency-test.py`.
    3. Write review summary to `docs/terminal-execution/022-p2-review.md`: exact command/script, saved log, pass/fail (FR-012, SC-007), failure notes, GO/NO-GO for P3.
    4. Print: `P2 review: GO — proceed to P3 rollback validation` or NO-GO with blocker.
  - **Acceptance Criteria:** `docs/terminal-execution/022-p2-review.md` exists with GO/NO-GO decision.

**Checkpoint**: P2 complete. Idempotency cache proven. Ready for P3 rollback validation.

---

## Phase 4: P3 — Rollback Validation (US3)

**Goal**: Prove that clearing KV cache and replaying the same prompt from scratch produces identical output. Demonstrates safe state restoration (spec US3, FR-022, SC-008).

**Independent Test**: Run the same chain twice. The second run (rollback replay) should produce the same token as the first run (P1 chain). Both use `Forward` RPC with `keep_kv=False` (full re-prefill).

**Prerequisites**: Phase 3 GO decision. Workers still running.

### P3 — Implementation

- [ ] T023 [US3] Run rollback replay via `scripts/client.py`
  - **Context:** A second chain execution with identical parameters (same prompt, model, temperature=0) proves that full re-prefill produces deterministic output (research.md §6). Uses the same `client.py --max-tokens 1` invocation.
  - **Execution Steps:**
    1. Source model vars. Set MODEL_PATH.
    2. Run: `python scripts/client.py --config scripts/cluster_small_local.yaml --model-path "$MODEL_PATH" --prompt "The capital of France is" --max-tokens 1 &> docs/terminal-execution/023-rollback-localhost.log`
    3. Check exit code. Extract the token output from the log.
    4. Print: `PASS: rollback replay completed (exit code 0)` or FAIL with reason.
    5. Print log path.
  - **Handling/Constraints:** This is a second, independent chain run — it does NOT depend on P1's KV state. `keep_kv` is False by default for the first step, so KV cache is cleared before prefill. If the workers have crashed since P1, restart them per T014 before running.
  - **Acceptance Criteria:** `docs/terminal-execution/023-rollback-localhost.log` exists. Exit code is 0.

- [ ] T024 [US3] Compare rollback replay output to P1 chain output
  - **Context:** The rollback token must match the P1 chain token for rollback to be considered validated. Mismatch indicates non-deterministic behavior or state corruption.
  - **Execution Steps:**
    1. Extract token from P1: `grep -i 'TOPTOKS_CHAIN\|selected.token' docs/terminal-execution/017-chain-localhost.log`
    2. Extract token from P3: `grep -i 'TOPTOKS_CHAIN\|selected.token' docs/terminal-execution/023-rollback-localhost.log`
    3. Compare tokens (text or ID). Write comparison to `docs/terminal-execution/024-rollback-comparison.md`.
    4. If tokens match: SC-008 PASS (local rollback validated).
    5. If tokens differ: document the difference. Check if P1 and P3 used the same baseline parameters. Verify worker processes haven't been restarted (no state change).
    6. Print: `PASS: rollback tokens match` or `FAIL: tokens differ — see docs/terminal-execution/024-rollback-comparison.md`
  - **Handling/Constraints:** GPU non-determinism may cause token-level differences at extreme edge cases (constitution I note). If CPU fallback was used (`--gpu-backend cpu`), tokens MUST be identical. If GPU was used and tokens differ, document and investigate whether the difference is within acceptable GPU nondeterminism bounds.
  - **Acceptance Criteria:** `docs/terminal-execution/024-rollback-comparison.md` exists with comparison result and SC-008 status.

- [ ] T025 [US3] P3 evidence review gate
  - **Context:** Review rollback evidence before proceeding to remote transport tests (P4).
  - **Execution Steps:**
    1. Review `docs/terminal-execution/023-rollback-localhost.log` and `docs/terminal-execution/024-rollback-comparison.md`.
    2. Write review summary to `docs/terminal-execution/025-p3-review.md`: exact commands, pass/fail, failure notes, GO/NO-GO for P4 (ngrok TCP).
    3. If tokens match: "P3 complete. Rollback validated. Proceed to Phase 5 (P4)."
    4. If tokens differ: HALT. Do not proceed to ngrok tests. Document root cause.
  - **Acceptance Criteria:** `docs/terminal-execution/025-p3-review.md` exists with GO/NO-GO decision.

**Checkpoint**: P3 complete. Rollback produces consistent output. Ready for P4 ngrok transport.

---

## Phase 5: P4 — ngrok TCP Transport Test (US4)

**Goal**: Prove that inference behavior is independent of transport by running the same chain through an ngrok TCP tunnel (spec US4, FR-023, FR-024, SC-009).

**Independent Test**: Expose one worker via ngrok TCP, update the cluster YAML with the ngrok endpoint, run the same chain, and verify the output token matches P1 and P3 tokens.

**Prerequisites**: Phase 4 GO decision. Workers still running. ngrok installed and authenticated (user provides auth token privately — never logged).

### P4 — Implementation

- [ ] T026 [US4] Expose worker 1 via ngrok TCP tunnel
  - **Context:** Worker 1 (port 5531) is exposed through ngrok TCP. The ngrok public endpoint replaces the YAML `address`/`port` for that worker. Only the gRPC port is tunneled (no shell, SSH, or HTTP).
  - **Execution Steps:**
    1. The operator (user) runs: `ngrok tcp 5531` in a separate terminal. ngrok prints: `Forwarding tcp://0.tcp.ngrok.io:XXXXX -> localhost:5531`
    2. The operator notes the public host (e.g., `0.tcp.ngrok.io`) and port (e.g., `12345`). These values are used in the next task.
    3. Do NOT log the ngrok auth token. Do NOT save ngrok output containing the token.
    4. Print: `PASS: ngrok tunnel active — host=..., port=...` (only the public endpoint, no auth token).
  - **Handling/Constraints:** ngrok must already be installed and authenticated. The operator provides the auth token in their private environment. If ngrok is not installed, halt and instruct the operator to install it. The ngrok process must stay running for the duration of P4.
  - **Acceptance Criteria:** ngrok is running and forwarding TCP to `localhost:5531`. The public host and port are known.

- [ ] T027 [US4] Update cluster YAML with ngrok endpoint
  - **Context:** The cluster YAML must be updated to use the ngrok public address for worker 1. Other workers remain on localhost. Transport abstraction (FR-023) means no code changes are needed — only YAML changes.
  - **Execution Steps:**
    1. Edit `scripts/cluster_small_local.yaml` — change `workers[1].address` from `"127.0.0.1"` to the ngrok public host (e.g., `"0.tcp.ngrok.io"`).
    2. Change `workers[1].port` from `5531` to the ngrok public port (e.g., `12345`).
    3. Workers 0 and 2 remain unchanged (`127.0.0.1:5530`, `127.0.0.1:5532`).
    4. Verify YAML still parses: `python3 -c "import yaml; yaml.safe_load(open('scripts/cluster_small_local.yaml'))"`
    5. Print: `PASS: cluster YAML updated with ngrok endpoint` or FAIL if YAML is invalid.
  - **Handling/Constraints:** Do NOT log the ngrok auth token in the YAML or any file. Only the public host and port go in the YAML. The original localhost YAML is not preserved — this is fine as the ngrok test proves transport independence.
  - **Acceptance Criteria:** `scripts/cluster_small_local.yaml` has worker 1's address and port set to the ngrok public endpoint. YAML is valid.

- [ ] T028 [US4] Validate ngrok cluster connectivity
  - **Context:** `validate_cluster.py` must confirm that worker 1 is reachable through the ngrok tunnel (Info RPC succeeds). This validates transport-layer connectivity before inference.
  - **Execution Steps:**
    1. Run: `python scripts/validate_cluster.py --config scripts/cluster_small_local.yaml &> docs/terminal-execution/028-validate-ngrok.log`
    2. Check exit code. 0 = all workers reachable, including worker 1 through ngrok.
    3. If exit code 2 (unreachable), verify ngrok is still running and the public endpoint is correct.
    4. Print: `PASS: ngrok cluster validated` or FAIL with exit code and reason.
  - **Handling/Constraints:** The validation MUST succeed before running the chain. If ngrok connection drops, the operator must restart the tunnel and re-validate.
  - **Acceptance Criteria:** `docs/terminal-execution/028-validate-ngrok.log` exists. Exit code is 0.

- [ ] T029 [US4] Run distributed chain over ngrok transport
  - **Context:** The same chain client invocation, but worker 1 is now reached through ngrok TCP. Inference behavior must be identical to localhost (FR-023).
  - **Execution Steps:**
    1. Source model vars. Set MODEL_PATH.
    2. Run: `python scripts/client.py --config scripts/cluster_small_local.yaml --model-path "$MODEL_PATH" --prompt "The capital of France is" --max-tokens 1 &> docs/terminal-execution/029-chain-ngrok.log`
    3. Check exit code. Extract the token output.
    4. Print: `PASS: ngrok chain completed (exit code 0)` or FAIL with reason.
  - **Handling/Constraints:** If the chain fails with a gRPC error (`UNAVAILABLE`, `DEADLINE_EXCEEDED`), this is a transport failure, not an inference failure — report separately. If the chain succeeds but produces a different token, this is an inference failure.
  - **Acceptance Criteria:** `docs/terminal-execution/029-chain-ngrok.log` exists. Exit code is 0.

- [ ] T030 [US4] Compare ngrok chain output to P1 and P3 tokens
  - **Context:** The ngrok chain token must match the P1 localhost token and P3 rollback token. A match proves transport independence. A mismatch is either a transport issue or an inference regression.
  - **Execution Steps:**
    1. Extract tokens from P1, P3, and P4 logs.
    2. Compare all three. Write result to `docs/terminal-execution/030-ngrok-comparison.md`.
    3. If all three tokens match: SC-009 PASS. Transport independence proven.
    4. If ngrok token differs but P1==P3: transport is introducing non-determinism — investigate gRPC timeout/retry behavior.
    5. Print: `PASS: ngrok token matches P1 and P3` or FAIL with which token differs.
  - **Acceptance Criteria:** `docs/terminal-execution/030-ngrok-comparison.md` exists with comparison result and SC-009 status.

- [ ] T031 [US4] P4 evidence review gate
  - **Context:** Review ngrok transport evidence before proceeding to Kaggle (P5).
  - **Execution Steps:**
    1. Review `docs/terminal-execution/028-validate-ngrok.log`, `docs/terminal-execution/029-chain-ngrok.log`, `docs/terminal-execution/030-ngrok-comparison.md`.
    2. Write review summary to `docs/terminal-execution/031-p4-review.md`: exact commands, pass/fail, transport vs inference error separation, GO/NO-GO for P5 (Kaggle).
    3. Print GO/NO-GO decision.
  - **Acceptance Criteria:** `docs/terminal-execution/031-p4-review.md` exists with GO/NO-GO.

**Checkpoint**: P4 complete. Transport independence proven via ngrok TCP. Ready for P5 Kaggle.

---

## Phase 6: P5 — Kaggle Dual-GPU Small-Model Chain (US4 extended)

**Goal**: Rebuild the pipeline from scratch in a Kaggle notebook with two Tesla T4 GPUs and run the small-model chain (spec US4 acceptance scenarios 2–3, FR-025, FR-026, SC-010).

**Independent Test**: Open a fresh Kaggle notebook, follow rebuild instructions, run the chain, compare output to P1/P3/P4 tokens.

**Prerequisites**: Phase 5 GO decision. Kaggle account with GPU notebook access.

### P5 — Implementation

- [ ] T032 [US4] Create Kaggle rebuild instructions (notebook or markdown)
  - **Context:** Kaggle is ephemeral (constitution IX). Every session must be rebuildable from scratch. The instructions must cover: clone repos, checkout pinned commits, apply patches, build, create slices, start workers, run chain.
  - **Execution Steps:**
    1. Write rebuild instructions to `docs/terminal-execution/032-kaggle-rebuild.md`.
    2. Include: (a) how to clone Nakshatra repo and checkout the feature branch, (b) how to clone llama.cpp and checkout the base commit from `docs/terminal-execution/003-base-commit.txt`, (c) how to upload or access the sub-GGUFs (scp from local, direct download from a hosted location, or regenerate on Kaggle), (d) how to install Python deps (grpcio, grpcio-tools, PyYAML, llama-cpp-python), (e) how to apply patches, build daemon with CUDA on Kaggle, (f) how to create slices from the uploaded model, (g) YAML for 2-worker chain (GPU 0 = middle slice, GPU 1 = last slice), (h) how to start workers with `CUDA_VISIBLE_DEVICES` to pin GPUs, (i) how to run client.py from local machine through ngrok.
    3. Instructions must assume the notebook may restart at any time. Every step must be idempotent or check for prior completion.
    4. Print: `PASS: Kaggle rebuild instructions saved` or FAIL.
  - **Handling/Constraints:** Do NOT include any secrets (ngrok token, Kaggle API key, Hugging Face token) in the instructions. The ngrok tunnel for Kaggle is opened by the operator separately.
  - **Acceptance Criteria:** `docs/terminal-execution/032-kaggle-rebuild.md` exists and covers all 9 sub-items.

- [ ] T033 [US4] Execute Kaggle dual-GPU small-model chain
  - **Context:** Run the chain on Kaggle following the rebuild instructions. The client runs locally; workers run on Kaggle T4 GPUs through ngrok tunnels. Logs from both sides must be consolidated into local evidence.
  - **Execution Steps:**
    1. Open a fresh Kaggle notebook with GPU accelerator (2×T4).
    2. Follow the rebuild instructions from T032 exactly. Every notebook cell output is the Kaggle-side log.
    3. Start workers on Kaggle: w1 (middle slice) on GPU 0, w2 (last slice) on GPU 1. Save worker startup output in the notebook.
    4. Open ngrok tunnels from Kaggle to expose worker ports.
    5. Update local cluster YAML with Kaggle ngrok endpoints.
    6. Run `validate_cluster.py` and `client.py` from the LOCAL machine. Save local client output to `docs/terminal-execution/033-kaggle-client-local.log`.
    7. Download Kaggle notebook output (or export notebook cells) from Kaggle to the local machine. Save as `docs/terminal-execution/033-kaggle-notebook-output.log`.
    8. If notebook download is not available, copy/paste the relevant cell outputs into `docs/terminal-execution/033-kaggle-notebook-output.log`.
    9. Print: `PASS: Kaggle chain completed` or FAIL with reason. Print which logs are local and which are Kaggle-exported.
  - **Handling/Constraints:** Kaggle sessions time out. The rebuild instructions must account for this. If the session terminates mid-execution, restart from scratch. The 16 GB T4 VRAM limit must be respected — check memory headroom per FR-021 and T014a methodology. Log transfer from Kaggle to local must preserve all command output; if full download is infeasible, document the method used.
  - **Acceptance Criteria:** Both `docs/terminal-execution/033-kaggle-client-local.log` and `docs/terminal-execution/033-kaggle-notebook-output.log` exist. Chain completes end-to-end. Evidence is consolidated locally.

- [ ] T034 [US4] P5 evidence review gate
  - **Context:** Compare Kaggle chain output to P1/P3/P4 tokens. If match, the full pipeline is proven across localhost, ngrok, and Kaggle environments.
  - **Execution Steps:**
    1. Extract Kaggle chain token from `docs/terminal-execution/033-kaggle-client-local.log`.
    2. Compare to P1, P3, P4 tokens. Write result to `docs/terminal-execution/034-kaggle-comparison.md`.
    3. Verify Kaggle-side logs exist at `docs/terminal-execution/033-kaggle-notebook-output.log`.
    4. Write review summary to `docs/terminal-execution/034-p5-review.md` with pass/fail, any transport/inference notes, and overall SC-010 status.
  - **Acceptance Criteria:** `docs/terminal-execution/034-p5-review.md` exists with GO/NO-GO and SC-010 status.

**Checkpoint**: P5 complete. Small-model chain proven across all target environments.

---

## Phase 7: Polish & Evidence Review

**Purpose**: Cross-phase evidence consolidation, quickstart update with actual results, and final acceptance gate.

- [ ] T035 Consolidate evidence across all phases into final acceptance report
  - **Context:** Every phase produced review gate documents. This task consolidates them into a single acceptance report mapping each success criterion (SC-001 through SC-012) to its evidence.
  - **Execution Steps:**
    1. Create `docs/terminal-execution/035-final-acceptance.md`.
    2. For each SC-001 through SC-012, list: the criterion text, which task produced the evidence, the log file path, and pass/fail/BLOCKED/NOT TESTABLE status.
    3. SC-002 — if BLOCKED per T018, state "BLOCKED: requires token ID extraction method (T011) to produce numeric token ID before SC-002 can be accepted." If PASS, cite token ID values.
    4. SC-003 — always record as "NOT TESTABLE — Forward RPC returns only selected token ID, not logits. SC-003 requires logit-level output unavailable from the current Forward RPC per worker-protocol.md. Deferred to Inference stream or future logits-enabled ForwardResponse."
    5. SC-004 — logs exist for all required stages. Map to: T016 (setup review confirms build/slice/worker/baseline logs), plus phase artifacts: T017 chain log, T017a diagnostics, T010 baseline evidence, T012 slice logs, T008 build log, T014 worker logs. SC-004 PASS if all are present and non-empty.
    6. SC-005 — every milestone has exact command, saved log, expected output, failure mode notes, pass/fail, and next-step. Map to review gate tasks: T016 (setup), T019 (P1), T022 (P2), T025 (P3), T031 (P4), T034 (P5). SC-005 PASS if all six review gates are GO.
    7. SC-006 — reference `docs/terminal-execution/017a-chain-diagnostics.md` from T017a. If present and complete, SC-006 PASS.
    8. SC-011 (no out-of-scope content) — verify by searching all task outputs for banned terms. Confirm none present.
  - **Acceptance Criteria:** `docs/terminal-execution/035-final-acceptance.md` maps every SC to evidence and status, with SC-003 explicitly documented as NOT TESTABLE.

- [ ] T036 Update `specs/001-personal-pipeline-inference/quickstart.md` with actual results from task execution
  - **Context:** The quickstart was written as a draft plan. After all tasks execute, it should be updated with actual pass/fail results, any deviations from the original plan, and lessons learned.
  - **Execution Steps:**
    1. For each quickstart step (1–14), check if the corresponding task produced results that differ from the expected output.
    2. Update the "Expected:" lines with actual results.
    3. If any step failed or had to be modified, add a "What actually happened" note.
    4. Add a "Lessons Learned" section at the bottom: any architecture-specific gotchas, nvcc issues, patch compatibility findings, model quirks.
  - **Acceptance Criteria:** `quickstart.md` is updated with actual execution results.

- [ ] T037 Final review: verify no secrets in any log file
  - **Context:** FR-020 mandates that logs MUST NOT contain secrets. Before closing the feature, every log file under `docs/terminal-execution/` must be scanned.
  - **Execution Steps:**
    1. Scan all files under `docs/terminal-execution/` for common secret patterns: `ngrok token`, `Authorization:`, `Bearer`, `password`, `secret`, `api_key`, `--auth`, `--token`.
    2. Also scan `scripts/cluster_small_local.yaml` for any token-like values.
    3. If any secret is found: redact it, note the file and line, and re-save the file.
    4. Write scan result to `docs/terminal-execution/037-secrets-scan.md`.
    5. Print: `PASS: no secrets found in any log` or `FAIL: secrets found and redacted — see docs/terminal-execution/037-secrets-scan.md`
  - **Acceptance Criteria:** `docs/terminal-execution/037-secrets-scan.md` confirms zero secrets across all log files.

**Final Checkpoint**: All 7 phases complete. Feature ready for review and archive.

---

## Dependencies & Execution Order

### Phase Dependencies

```
Phase 1 (Setup) ──► Phase 2 (P1/US1) ──► Phase 3 (P2/US2) ──► Phase 4 (P3/US3)
                                                                       │
                                                                       ▼
                                              Phase 7 (Polish) ◄── Phase 5 (P4/US4)
                                                                       │
                                                                       ▼
                                                              Phase 6 (P5/US4)
```

- **Phase 1 (Setup)**: No dependencies. Can start immediately after task review.
- **Phase 2 (P1)**: Depends on Phase 1 GO decision. BLOCKS all subsequent phases.
- **Phase 3 (P2)**: Depends on Phase 2 GO (chain must produce valid output before idempotency validation).
- **Phase 4 (P3)**: Depends on Phase 3 GO (idempotency must be proven before rollback).
- **Phase 5 (P4)**: Depends on Phase 4 GO (rollback must pass before remote transport).
- **Phase 6 (P5)**: Depends on Phase 5 GO (ngrok transport must work before Kaggle).
- **Phase 7 (Polish)**: Depends on Phases 1–6 completion.

### Within Phase 1 (Setup)

```
T001 ──► T002, T003, T004, T005 (parallel group)
              │
              ▼
            T006 ──► T007 ──► T008 ──► T009 ──► T010 ──► T011 ──► T012 ──► T013 ──► T014 ──► T014a ──► T015 ──► T016
```

- T002, T003, T004, T005 are all read-only and can run in parallel.
- T006–T016 are strictly sequential (each depends on the previous task's output). T014a (memory report) runs after T014 (workers started) and before T015 (cluster validation).

### Within Phase 2 (P1)

```
T017 ──► T017a ──► T018 ──► T019
```

### Within Phase 3 (P2)

```
T020 ──► T021 ──► T022
```

- T020 is read-only validation of the script; T021 executes it; T022 reviews.

### Within Phase 4 (P3)

```
T023 ──► T024 ──► T025
```

### Within Phase 5 (P4)

```
T026 ──► T027 ──► T028 ──► T029 ──► T030 ──► T031
```

### Within Phase 6 (P5)

```
T032 ──► T033 ──► T034
```

### Within Phase 7 (Polish)

```
T035, T036, T037 (all parallel — different output files)
```

### Parallel Opportunities

| Group | Tasks | Reason |
|-------|-------|--------|
| Setup inspection | T002, T003, T004, T005 | All read-only. T002 checks nvcc. T003 audits source files. T004 checks Qwen3.5 arch. T005 verifies quickstart snippets. No shared state. |
| Polish | T035, T036, T037 | T035 writes final acceptance report. T036 updates quickstart. T037 scans logs for secrets. Different output files. |

All other tasks are sequential within their phases due to file creation dependencies (each task's output is the next task's input).

---

## Implementation Strategy

### MVP First (Phase 1 + Phase 2)

1. Complete all 17 Setup tasks (T001–T014a, T015–T016) → local environment ready with memory report.
2. Complete P1 (T017, T017a, T018, T019) → distributed chain produces correct token with diagnostics.
3. **STOP and VALIDATE**: First correctness gate passed. The system proves plain pipeline inference works on localhost.
4. This is the minimum viable feature — it demonstrates core value (distributed inference correctness).

### Incremental Delivery

| Milestone | Phases | What It Proves |
|-----------|--------|----------------|
| M1: Local Correctness | 1–2 | Distributed chain matches full-model baseline on localhost, with memory report and chain diagnostics |
| M2: Diagnostics | +3 | Idempotent worker protocol prevents duplicate state mutation |
| M3: Rollback | +4 | Safe state restoration works for retry/recovery |
| M4: Remote Transport | +5 | ngrok TCP transport is independent of inference behavior |
| M5: Cloud GPU | +6 | Kaggle dual-GPU rebuildable chain passes |
| M6: Evidence Complete | +7 | All success criteria documented and reviewed |

Each milestone adds value without breaking prior milestones.

### Task Count Summary

| Phase | Tasks | Story |
|-------|-------|-------|
| Phase 1: Setup | T001–T014a, T015–T016 (17 tasks) | — |
| Phase 2: P1 | T017, T017a, T018, T019 (4 tasks) | US1 |
| Phase 3: P2 | T020–T022 (3 tasks) | US2 |
| Phase 4: P3 | T023–T025 (3 tasks) | US3 |
| Phase 5: P4 | T026–T031 (6 tasks) | US4 |
| Phase 6: P5 | T032–T034 (3 tasks) | US4 |
| Phase 7: Polish | T035–T037 (3 tasks) | — |
| **Total** | **39 tasks** | |

### Suggested MVP Scope

MVP = Phase 1 (Setup) + Phase 2 (P1) = 21 tasks. After MVP, the system proves distributed inference correctness on localhost with memory reporting and chain diagnostics. Subsequent phases add idempotency (P2), rollback (P3), remote transport (P4), and cloud GPU (P5).

### Notes

- [P] tasks = different files, no dependencies on incomplete tasks. Only T002–T005 and T035–T037 are marked [P].
- [Story] label maps tasks to user stories for traceability. Setup and Polish tasks have no story label. T014a and T017a have no story label (cross-cutting concerns from constitution and spec requirements).
- Each phase has an evidence review gate task (T016, T019, T022, T025, T031, T034) per constitution XIII.
- No implementation code should be written before task review. Tasks that require code changes (T007 patches, T032 Kaggle instructions) are explicitly scoped. T014a and T017a may create one-time diagnostic scripts under `docs/terminal-execution/` as execution artifacts — these are NOT permanent code.
- After each task, commit evidence files to the feature branch. After each phase checkpoint, validate independence before proceeding.

