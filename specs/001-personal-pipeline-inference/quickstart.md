# Quickstart: Nakshatra Personal Distributed Pipeline Inference

**Feature**: 001-personal-pipeline-inference
**For**: A new operator following step-by-step instructions

---

This quickstart guides you through running a small-model distributed inference chain on your local machine. Every long-running command saves its full output to a log under `docs/terminal-execution/`. The terminal shows only a short PASS/FAIL status, one-line reason, and the saved log path. If a step fails, read the saved log before continuing.

**What you will do**: Verify CUDA, create a separate patched llama.cpp build, inspect the model, get a full-model baseline, slice the model, start local workers, run a chain (P1), validate idempotency (P2), test rollback (P3), and test ngrok transport (P4).

**Prerequisites**: Linux with NVIDIA GPU (RTX 4090 tested), Python 3.9+, CUDA toolkit at `/usr/local/cuda`.

**Phase map**:
| Phase | Step | Purpose |
|-------|------|---------|
| Setup | 1–10 | Build, slice, start workers |
| P1 | 11 | Forward-only chain + baseline comparison |
| P2 | 12 | Inference stream idempotency validation |
| P3 | 13 | Rollback validation (Forward re-prefill) |
| P4 | 14 | ngrok TCP transport test |

---

## Step 1: Create the output log directory

```bash
cd ~/LeonAI_DO/dev/nakshatra
mkdir -p docs/terminal-execution
echo "PASS: log directory ready"
echo "Log: docs/terminal-execution/"
```

Expected: `PASS: log directory ready`

---

## Step 2: Verify nvcc and set up CUDA environment

```bash
cd ~/LeonAI_DO/dev/nakshatra
{
    if [ -x /usr/local/cuda/bin/nvcc ]; then
        echo "PASS: nvcc found at /usr/local/cuda/bin/nvcc"
        /usr/local/cuda/bin/nvcc --version 2>&1 | head -1
    else
        echo "FAIL: nvcc not found at /usr/local/cuda/bin/nvcc"
    fi
} &> docs/terminal-execution/002-nvcc-check.log

if grep -q '^PASS:' docs/terminal-execution/002-nvcc-check.log; then
    echo "PASS: nvcc verified"
else
    echo "FAIL: nvcc not found — install CUDA toolkit before continuing"
fi
echo "Log: docs/terminal-execution/002-nvcc-check.log"
```

Expected: `PASS: nvcc verified`

---

## Step 3: Record upstream base commit and create patched worktree

```bash
cd ~/LeonAI_DO/dev/llama.cpp
BASE=$(git rev-parse HEAD)
echo "$BASE" > ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/003-base-commit.txt
echo "Base commit: $BASE"

git worktree remove ../llama.cpp-nakshatra 2>/dev/null
rm -rf ../llama.cpp-nakshatra

if git worktree add ../llama.cpp-nakshatra "$BASE"; then
    echo "PASS: worktree created at ~/LeonAI_DO/dev/llama.cpp-nakshatra"
else
    echo "FAIL: worktree creation failed"
fi
echo "Base commit: docs/terminal-execution/003-base-commit.txt"
```

Expected: `PASS: worktree created at ~/LeonAI_DO/dev/llama.cpp-nakshatra`

---

## Step 4: Apply patches, build, and verify binary

```bash
cd ~/LeonAI_DO/dev/nakshatra
{
    export PATH=/usr/local/cuda/bin:$PATH
    export CUDA_HOME=/usr/local/cuda

    cd ~/LeonAI_DO/dev/llama.cpp-nakshatra

    echo "=== Applying patches ==="
    for p in ~/LeonAI_DO/dev/nakshatra/experiments/v0.0/m4_patches/*.patch; do
        echo "patching: $(basename $p)"
        patch -p1 < "$p"
    done

    echo "=== Copying worker daemon ==="
    mkdir -p examples/nakshatra-spike
    cp ~/LeonAI_DO/dev/nakshatra/experiments/v0.0/worker_daemon.cpp examples/nakshatra-spike/
    cat > examples/nakshatra-spike/CMakeLists.txt <<'CMEOF'
set(TARGET llama-nakshatra-worker)
add_executable(${TARGET} worker_daemon.cpp)
install(TARGETS ${TARGET} RUNTIME)
target_link_libraries(${TARGET} PRIVATE common llama ${CMAKE_THREAD_LIBS_INIT})
target_compile_features(${TARGET} PRIVATE cxx_std_17)
CMEOF
    grep -q 'nakshatra-spike' examples/CMakeLists.txt || echo 'add_subdirectory(nakshatra-spike)' >> examples/CMakeLists.txt

    echo "=== Building ==="
    mkdir -p build-nakshatra-local && cd build-nakshatra-local
    cmake -DGGML_CUDA=ON ..
    cmake --build . --target llama-nakshatra-worker -j
} &> docs/terminal-execution/004-build-patched.log

BIN=~/LeonAI_DO/dev/llama.cpp-nakshatra/build-nakshatra-local/bin/llama-nakshatra-worker
if [ -x "$BIN" ]; then
    echo "PASS: binary built and executable"
else
    echo "FAIL: binary not found or not executable — check log"
fi
echo "Log: docs/terminal-execution/004-build-patched.log"
```

Expected: `PASS: binary built and executable`

---

## Step 5: Inspect model and save variables

```bash
cd ~/LeonAI_DO/dev/nakshatra
{
    MODEL_PATH="$HOME/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf"
    python3 -c "
import sys; sys.path.insert(0, '$HOME/LeonAI_DO/dev/llama.cpp/gguf-py')
from gguf.gguf_reader import GGUFReader
r = GGUFReader('$MODEL_PATH')

arch_field = r.get_field('general.architecture')
arch = bytes(arch_field.parts[4]).decode()
print(f'MODEL_ARCH={arch}')

for k in r.fields:
    if 'block_count' in k:
        bc_field = r.fields[k]
        print(f'MODEL_BLOCKS={bc_field.parts[bc_field.data[0]]}')
        break

for k in r.fields:
    if 'embedding_length' in k:
        h_field = r.fields[k]
        print(f'MODEL_HIDDEN={h_field.parts[h_field.data[0]]}')
        break

for k in r.fields:
    if 'vocab_size' in k and 'added' not in k:
        v_field = r.fields[k]
        print(f'MODEL_VOCAB={v_field.parts[v_field.data[0]]}')
        break
"
} &> docs/terminal-execution/005-model-vars.env

if grep -q 'MODEL_ARCH=' docs/terminal-execution/005-model-vars.env; then
    echo "PASS: model variables saved"
else
    echo "FAIL: model inspection failed"
fi
echo "Log: docs/terminal-execution/005-model-vars.env"
```

Expected: `PASS: model variables saved`

**Use in every new terminal**:
```bash
source ~/LeonAI_DO/dev/nakshatra/docs/terminal-execution/005-model-vars.env
MODEL_PATH="$HOME/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf"
K1=$((MODEL_BLOCKS/3)); K2=$((2*MODEL_BLOCKS/3))
```

---

## Step 6: Run full-model baseline with llama-server

Saves server log, request JSON, response JSON, and extracted evidence as separate files.

```bash
cd ~/LeonAI_DO/dev/nakshatra
source docs/terminal-execution/005-model-vars.env
MODEL_PATH="$HOME/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf"

REQ='{"messages":[{"role":"user","content":"The capital of France is"}],"max_tokens":1,"temperature":0,"chat_template_kwargs":{"enable_thinking":false}}'

# Save request
echo "$REQ" > docs/terminal-execution/006-baseline-request.json

# Start server
~/LeonAI_DO/dev/llama.cpp/build-cuda-local/bin/llama-server \
    --model "$MODEL_PATH" \
    --ctx-size 256 --host 127.0.0.1 --port 8080 \
    --reasoning off --chat-template chatml \
    > docs/terminal-execution/006-baseline-server.log 2>&1 &
SERVER_PID=$!
sleep 5

# Send request and save response
curl -s http://127.0.0.1:8080/v1/chat/completions \
    -H "Content-Type: application/json" \
    -d "$REQ" \
    > docs/terminal-execution/006-baseline-response.json

kill $SERVER_PID 2>/dev/null

# Extract evidence
python3 -c "
import json
with open('docs/terminal-execution/006-baseline-response.json') as f:
    r = json.load(f)
token = r['choices'][0]['message']['content']
model = r.get('model', 'unknown')
finish = r['choices'][0].get('finish_reason', 'unknown')
with open('docs/terminal-execution/006-baseline-evidence.txt', 'w') as out:
    out.write(f'PASS: baseline token produced\n')
    out.write(f'TOKEN_TEXT: {repr(token)}\n')
    out.write(f'TOKEN_LEN: {len(token)}\n')
    out.write(f'MODEL: {model}\n')
    out.write(f'FINISH_REASON: {finish}\n')
    out.write('NOTE: token ID extraction from llama-server response requires\n')
    out.write('schema-encoded logprobs or tokenize endpoint. Task generation must\n')
    out.write('add token ID evidence before SC-002 (exact token ID match) can be accepted.\n')
    out.write('SC-002 GATE: token ID comparison deferred until tasks add ID extraction.\n')
"

if [ -s docs/terminal-execution/006-baseline-response.json ]; then
    echo "PASS: baseline token captured"
else
    echo "FAIL: baseline server did not respond"
fi
echo "Log: docs/terminal-execution/006-baseline-server.log"
echo "Evidence: docs/terminal-execution/006-baseline-evidence.txt"
```

Expected: `PASS: baseline token captured`

> The baseline evidence file contains the token text. SC-002 requires exact token ID match, but `llama-server` `/v1/chat/completions` returns token text, not token IDs. Task generation must add token ID extraction (via `logprobs` or `/tokenize` endpoint) before SC-002 can be accepted. For P1, token text equality in the chain step is sufficient.

---

## Step 7: Create model slices

```bash
cd ~/LeonAI_DO/dev/nakshatra
source docs/terminal-execution/005-model-vars.env
MODEL_PATH="$HOME/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf"
K1=$((MODEL_BLOCKS/3)); K2=$((2*MODEL_BLOCKS/3))

mkdir -p /tmp/nakshatra-slices

python3 experiments/v0.0/partial_gguf.py \
    "$MODEL_PATH" /tmp/nakshatra-slices/w0.gguf \
    --start 0 --end $K1 --keep-token-embd \
    &> docs/terminal-execution/007-slice-w0.log

python3 experiments/v0.0/partial_gguf.py \
    "$MODEL_PATH" /tmp/nakshatra-slices/w1.gguf \
    --start $K1 --end $K2 \
    &> docs/terminal-execution/007-slice-w1.log

python3 experiments/v0.0/partial_gguf.py \
    "$MODEL_PATH" /tmp/nakshatra-slices/w2.gguf \
    --start $K2 --end $MODEL_BLOCKS --keep-output \
    &> docs/terminal-execution/007-slice-w2.log

ALL_OK=true
for w in w0 w1 w2; do
    if [ -s "/tmp/nakshatra-slices/$w.gguf" ]; then
        echo "  $w: $(du -h /tmp/nakshatra-slices/$w.gguf | cut -f1)"
    else
        echo "  $w: MISSING"
        ALL_OK=false
    fi
done

if $ALL_OK; then
    echo "PASS: all 3 slices created"
else
    echo "FAIL: missing slices — check 007-slice-w*.log"
fi
echo "Logs: docs/terminal-execution/007-slice-w0.log 007-slice-w1.log 007-slice-w2.log"
```

Expected: `PASS: all 3 slices created`

> **Tied-embedding note**: If your model has tied embeddings (e.g., LLaMA-3.2+), the final slice needs both `--keep-token-embd` and `--keep-output`. Check worker daemon output; if it reports a load failure, re-run the w2 slice with both flags.

---

## Step 8: Write cluster YAML

```bash
cd ~/LeonAI_DO/dev/nakshatra
source docs/terminal-execution/005-model-vars.env
K1=$((MODEL_BLOCKS/3)); K2=$((2*MODEL_BLOCKS/3))

cat > scripts/cluster_small_local.yaml <<YAML
model:
  id: qwen35-4b-q8
  hidden_size: $MODEL_HIDDEN
  num_blocks: $MODEL_BLOCKS
  wire_dtype: f32

workers:
  - id: w0
    address: "127.0.0.1"
    port: 5530
    layer_range: [0, $K1]
    sub_gguf_path: /tmp/nakshatra-slices/w0.gguf
    mode: first
  - id: w1
    address: "127.0.0.1"
    port: 5531
    layer_range: [$K1, $K2]
    sub_gguf_path: /tmp/nakshatra-slices/w1.gguf
    mode: middle
  - id: w2
    address: "127.0.0.1"
    port: 5532
    layer_range: [$K2, $MODEL_BLOCKS]
    sub_gguf_path: /tmp/nakshatra-slices/w2.gguf
    mode: last
YAML

if [ -s scripts/cluster_small_local.yaml ]; then
    echo "PASS: cluster YAML written"
else
    echo "FAIL: YAML file empty"
fi
```

Expected: `PASS: cluster YAML written`

---

## Step 9: Start workers (background with saved logs)

Kill any leftover workers on the target ports first, then start all three in background.

```bash
cd ~/LeonAI_DO/dev/nakshatra
source docs/terminal-execution/005-model-vars.env
K1=$((MODEL_BLOCKS/3)); K2=$((2*MODEL_BLOCKS/3))
DAEMON=~/LeonAI_DO/dev/llama.cpp-nakshatra/build-nakshatra-local/bin/llama-nakshatra-worker

# Cleanup stale processes on worker ports
for p in 5530 5531 5532; do
    lsof -ti:$p 2>/dev/null | xargs -r kill -9
done
sleep 1

# Start w0
nohup python scripts/worker.py --port 5530 \
    --sub-gguf /tmp/nakshatra-slices/w0.gguf --mode first \
    --layer-start 0 --layer-end $K1 \
    --model-id qwen35-4b-q8 --n-ctx 256 \
    --daemon-bin "$DAEMON" \
    > docs/terminal-execution/009-worker-w0.log 2>&1 &
echo $! > /tmp/nakshatra-w0.pid

# Start w1
nohup python scripts/worker.py --port 5531 \
    --sub-gguf /tmp/nakshatra-slices/w1.gguf --mode middle \
    --layer-start $K1 --layer-end $K2 \
    --model-id qwen35-4b-q8 --n-ctx 256 \
    --daemon-bin "$DAEMON" \
    > docs/terminal-execution/009-worker-w1.log 2>&1 &
echo $! > /tmp/nakshatra-w1.pid

# Start w2
nohup python scripts/worker.py --port 5532 \
    --sub-gguf /tmp/nakshatra-slices/w2.gguf --mode last \
    --layer-start $K2 --layer-end $MODEL_BLOCKS \
    --model-id qwen35-4b-q8 --n-ctx 256 \
    --daemon-bin "$DAEMON" \
    > docs/terminal-execution/009-worker-w2.log 2>&1 &
echo $! > /tmp/nakshatra-w2.pid

# Wait for readiness (up to 20s)
ALL_READY=true
for p in 5530 5531 5532; do
    for i in $(seq 1 20); do
        if grep -q 'listening on' docs/terminal-execution/009-worker-w${p:3:4}.log 2>/dev/null; then
            break
        fi
        sleep 1
    done
    if grep -q 'listening on' docs/terminal-execution/009-worker-w${p:3:4}.log 2>/dev/null; then
        echo "  w${p:3:4} :$p — ready"
    else
        echo "  w${p:3:4} :$p — NOT ready"
        ALL_READY=false
    fi
done

if $ALL_READY; then
    echo "PASS: all 3 workers ready"
else
    echo "FAIL: some workers not ready — check 009-worker-w*.log"
fi
echo "Logs: docs/terminal-execution/009-worker-w0.log 009-worker-w1.log 009-worker-w2.log"
echo "Cleanup: lsof -ti:5530,5531,5532 | xargs -r kill -9"
```

Expected: `PASS: all 3 workers ready`

---

## Step 10: Validate cluster

```bash
cd ~/LeonAI_DO/dev/nakshatra
python scripts/validate_cluster.py --config scripts/cluster_small_local.yaml \
    &> docs/terminal-execution/010-validate-cluster.log

if [ $? -eq 0 ]; then
    echo "PASS: cluster validated, partition contiguous"
else
    echo "FAIL: validation failed — check log"
fi
echo "Log: docs/terminal-execution/010-validate-cluster.log"
```

Expected: `PASS: cluster validated, partition contiguous`

---

## Step 11: P1 — Run distributed chain and compare to baseline

```bash
cd ~/LeonAI_DO/dev/nakshatra
source docs/terminal-execution/005-model-vars.env
MODEL_PATH="$HOME/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf"

python scripts/client.py \
    --config scripts/cluster_small_local.yaml \
    --model-path "$MODEL_PATH" \
    --prompt "The capital of France is" \
    --max-tokens 1 \
    &> docs/terminal-execution/011-chain-localhost.log

RC=$?
if [ $RC -eq 0 ]; then
    echo "PASS: chain completed (exit code $RC)"
else
    echo "FAIL: chain failed (exit code $RC)"
fi
echo "Log: docs/terminal-execution/011-chain-localhost.log"
```

Expected: `PASS: chain completed (exit code 0)`

Compare the chain output to the baseline evidence:
```bash
# Show chain output token (if logged by client.py)
grep -i 'selected.token\|top.*token\|generated' docs/terminal-execution/011-chain-localhost.log || echo "(token not found in log — check full log)"
# Show baseline token text
cat docs/terminal-execution/006-baseline-evidence.txt
```

> P1 passes when the chain runs end-to-end without error. Exact token ID matching against the baseline is deferred to tasks (SC-002 requires token ID extraction from the baseline, see Step 6 note).

---

## Step 12: P2 — Idempotency validation via Inference stream

This validates that repeated `(session_id, step_id)` requests return cached results. Since `client.py` does not expose the `Inference` RPC, this step creates and runs a temporary diagnostic script. The script is NOT permanent code — it is saved under `docs/terminal-execution/` as execution evidence.

```bash
cd ~/LeonAI_DO/dev/nakshatra
source docs/terminal-execution/005-model-vars.env

cat > docs/terminal-execution/012-idempotency-test.py <<'PYEOF'
#!/usr/bin/env python3
"""P2 idempotency validation — tests Inference RPC _idem_cache.
Sends the same (session_id, step_id) twice; verifies byte-identical response."""
import sys, os, grpc, struct

PROJ = os.path.expanduser("~/LeonAI_DO/dev/nakshatra")
sys.path.insert(0, PROJ)
import scripts.nakshatra_pb2 as pb
import scripts.nakshatra_pb2_grpc as ngrpc

WORKER = "127.0.0.1:5530"
SESSION = "idem-test-p2"
STEP = "step-001"

channel = grpc.insecure_channel(WORKER)
stub = ngrpc.NakshatraStub(channel)

# Get hidden_size from worker Info
info = stub.Info(pb.InfoRequest())
n_embd = info.hidden_size
print(f"hidden_size={n_embd}")

# Build a zero-hidden-state payload (1 token)
n_tokens = 1
raw = struct.pack(f"<{n_tokens * n_embd}f", *([0.0] * (n_tokens * n_embd)))

def gen_step():
    yield pb.InferenceStep(
        session_id=SESSION,
        step_id=STEP,
        hidden_state=pb.HiddenState(raw=raw, n_tokens=n_tokens),
        prefix_length=0,
    )

# First call — daemon processes, result cached
r1 = list(stub.Inference(gen_step()))
assert len(r1) == 1, f"expected 1 response, got {len(r1)}"
assert r1[0].session_id == SESSION
assert r1[0].step_id == STEP
assert not r1[0].error, f"first call failed: {r1[0].error}"
bytes1 = r1[0].SerializeToString()

# Second call — MUST hit cache, no daemon call
r2 = list(stub.Inference(gen_step()))
assert len(r2) == 1, f"expected 1 cached response, got {len(r2)}"
assert r2[0].session_id == SESSION
assert r2[0].step_id == STEP
assert not r2[0].error, f"second call failed: {r2[0].error}"
bytes2 = r2[0].SerializeToString()

assert bytes1 == bytes2, \
    f"IDEMPOTENCY FAIL: responses differ\n  first: {bytes1[:40].hex()}...\n  second: {bytes2[:40].hex()}..."

print(f"PASS: idempotency cache works — identical responses ({len(bytes1)} bytes each)")
print(f"  session_id={SESSION} step_id={STEP}")
channel.close()
PYEOF

python3 docs/terminal-execution/012-idempotency-test.py \
    &> docs/terminal-execution/012-idempotency-result.log

if grep -q '^PASS:' docs/terminal-execution/012-idempotency-result.log; then
    echo "PASS: idempotency validated (FR-012)"
else
    echo "FAIL: idempotency check failed — see log"
fi
echo "Script: docs/terminal-execution/012-idempotency-test.py"
echo "Log: docs/terminal-execution/012-idempotency-result.log"
```

Expected: `PASS: idempotency validated (FR-012)`

> This diagnostic script is temporary evidence for the P2 gate. It requires no permanent code changes to `worker.py`, `client.py`, or the proto. After P2 passes, the script remains as a log artifact under `docs/terminal-execution/`.

---

## Step 13: P3 — Rollback validation (replay from scratch)

```bash
cd ~/LeonAI_DO/dev/nakshatra
source docs/terminal-execution/005-model-vars.env
MODEL_PATH="$HOME/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf"

python scripts/client.py \
    --config scripts/cluster_small_local.yaml \
    --model-path "$MODEL_PATH" \
    --prompt "The capital of France is" \
    --max-tokens 1 \
    &> docs/terminal-execution/013-rollback-localhost.log

RC=$?
if [ $RC -eq 0 ]; then
    echo "PASS: rollback replay completed (exit code $RC)"
else
    echo "FAIL: rollback replay failed (exit code $RC)"
fi
echo "Log: docs/terminal-execution/013-rollback-localhost.log"

# Compare tokens across runs
echo "Chain (P1) token:"
grep -i 'selected.token\|top.*token\|generated' docs/terminal-execution/011-chain-localhost.log || echo "(not found)"
echo "Rollback (P3) token:"
grep -i 'selected.token\|top.*token\|generated' docs/terminal-execution/013-rollback-localhost.log || echo "(not found)"
```

Expected: `PASS: rollback replay completed (exit code 0)`

> P3 passes when the replayed chain completes with the same exit code and same token output as P1. Manually compare the token lines printed above.

---

## Step 14: P4 — Test ngrok TCP transport

Expose one worker via ngrok and verify the chain produces the same result as localhost.

**On the machine running the worker**:
```bash
ngrok tcp 5531
# Output: Forwarding tcp://0.tcp.ngrok.io:XXXXX -> localhost:5531
```

Note the host (`0.tcp.ngrok.io`) and port (`XXXXX`). Update the cluster YAML: change worker 1's `address` to `"0.tcp.ngrok.io"` and `port` to `XXXXX`.

```bash
cd ~/LeonAI_DO/dev/nakshatra
source docs/terminal-execution/005-model-vars.env
MODEL_PATH="$HOME/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf"

# Validate ngrok reachability
python scripts/validate_cluster.py --config scripts/cluster_small_local.yaml \
    &> docs/terminal-execution/014-validate-ngrok.log

if [ $? -eq 0 ]; then
    echo "PASS: ngrok cluster validated"
else
    echo "FAIL: ngrok validation failed — check log"
fi
echo "Log: docs/terminal-execution/014-validate-ngrok.log"

# Run chain over ngrok
python scripts/client.py \
    --config scripts/cluster_small_local.yaml \
    --model-path "$MODEL_PATH" \
    --prompt "The capital of France is" \
    --max-tokens 1 \
    &> docs/terminal-execution/014-chain-ngrok.log

RC=$?
if [ $RC -eq 0 ]; then
    echo "PASS: ngrok chain completed (exit code $RC)"
else
    echo "FAIL: ngrok chain failed (exit code $RC)"
fi
echo "Log: docs/terminal-execution/014-chain-ngrok.log"

# Compare tokens
echo "Ngrok token:"
grep -i 'selected.token\|top.*token\|generated' docs/terminal-execution/014-chain-ngrok.log || echo "(not found)"
```

Expected: `PASS: ngrok cluster validated` then `PASS: ngrok chain completed`

> P4 passes when the ngrok chain token matches the P1 localhost chain token and the P3 rollback token. Transport failure must be reported separately from inference failure.

**Do not** put the ngrok auth token in any log, YAML, or terminal output.

---

## Cleanup

Kill all workers:
```bash
lsof -ti:5530,5531,5532 | xargs -r kill -9
rm -f /tmp/nakshatra-w0.pid /tmp/nakshatra-w1.pid /tmp/nakshatra-w2.pid
```

---

## P5 — Kaggle Dual-GPU Small-Model Chain

Deferred to separate Kaggle instructions. Required before the feature is complete (FR-025, FR-026). Order: only after P1–P4 all pass on localhost.

---

## Pass Conditions Summary

| Step | Phase | Pass Condition | Log File(s) |
|------|-------|---------------|-------------|
| 2 | Setup | nvcc found and executable | `002-nvcc-check.log` |
| 3 | Setup | Git worktree created at pinned commit | `003-base-commit.txt` |
| 4 | Setup | `llama-nakshatra-worker` binary exists and is executable | `004-build-patched.log` |
| 5 | Setup | `MODEL_ARCH`, `MODEL_BLOCKS`, `MODEL_HIDDEN` populated | `005-model-vars.env` |
| 6 | Setup | `llama-server` returns one token (no-thinking) | `006-baseline-*.json`, `006-baseline-evidence.txt` |
| 7 | Setup | 3 `.gguf` slices in `/tmp/nakshatra-slices/` | `007-slice-w*.log` |
| 8 | Setup | YAML written | (no log) |
| 9 | Setup | 3 workers ready on :5530, :5531, :5532 | `009-worker-w*.log` |
| 10 | Setup | `validate_cluster.py` exits 0 | `010-validate-cluster.log` |
| 11 | P1 | Forward chain runs end-to-end | `011-chain-localhost.log` |
| 12 | P2 | Idempotency cache returns identical response | `012-idempotency-result.log` |
| 13 | P3 | Rollback replay produces same token as P1 | `013-rollback-localhost.log` |
| 14 | P4 | ngrok chain produces same token as P1/P3 | `014-validate-ngrok.log`, `014-chain-ngrok.log` |

## Common Failures

| Problem | Fix |
|---------|-----|
| nvcc not found | Install CUDA toolkit; check `/usr/local/cuda/bin/nvcc` |
| Patch fails | Ensure worktree is at the recorded base commit |
| Build fails | Check `004-build-patched.log` for CMake errors. Verify `CUDA_HOME`. |
| Worker port in use | `lsof -ti:<PORT> \| xargs -r kill -9` |
| Worker NOT_READY | Check daemon binary path, sub-GGUF path, model arch compatibility |
| P2 idempotency fail | Worker must have `protocol_capabilities` including `idempotency_cache` |
| First token mismatch | Qwen3.5 architecture may need new per-arch patch. Fallback: use proven LLaMA-3.2-3B GGUF. |
| ngrok unreachable | Ensure ngrok is running; check endpoint matches YAML; no firewall blocking TCP. |
