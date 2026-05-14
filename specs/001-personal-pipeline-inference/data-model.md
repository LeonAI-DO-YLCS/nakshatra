# Data Model: Nakshatra Personal Distributed Pipeline Inference

**Feature**: 001-personal-pipeline-inference  
**Date**: 2026-05-14

## Entity Definitions

### 1. FullModelBaseline

A single-machine reference inference result used to validate distributed correctness.

| Field | Type | Description |
|-------|------|-------------|
| `model_path` | path | Absolute path to full GGUF |
| `model_arch` | string | GGUF architecture (e.g., "qwen35", "llama") |
| `model_commit` | string | llama.cpp base commit hash |
| `prompt` | string | Input prompt text |
| `temp` | float | Temperature (0 for greedy) |
| `n_ctx` | int | Context length |
| `n_predict` | int | Number of tokens to generate |
| `selected_token_id` | int | First generated token ID |
| `selected_token_text` | string | Detokenized first token |
| `logits_available` | bool | Whether logits were captured |
| `log_file` | path | Saved terminal output under `docs/terminal-execution/` |

**Validation**: `selected_token_id` is non-negative and within vocab range.

### 2. ModelSlice

A contiguous layer range of a model, assigned to one worker.

| Field | Type | Description |
|-------|------|-------------|
| `source_model_path` | path | Path to source full GGUF |
| `slice_path` | path | Path to generated sub-GGUF |
| `layer_start` | int | First block index (inclusive) |
| `layer_end` | int | One-past-last block index |
| `total_layers` | int | Total blocks in source model |
| `hidden_size` | int | Model embedding dimension |
| `has_token_embd` | bool | Includes token embedding weights |
| `has_lm_head` | bool | Includes output head weights |
| `mode` | enum | `first`, `middle`, or `last` |
| `file_size_bytes` | int | Sub-GGUF size on disk |

**Validation**:
- `0 <= layer_start < layer_end <= total_layers`
- All slices across workers form `[0, total_layers)` partition with no gaps or overlaps
- First worker: `has_token_embd == True`
- Last worker: `has_lm_head == True`
- `hidden_size` equal across all slices

### 3. WorkerConfig

Configuration for a single Nakshatra worker instance.

| Field | Type | Description |
|-------|------|-------------|
| `worker_id` | string | Human-readable identifier |
| `address` | string | `host:port` (localhost, Tailscale IP, or ngrok URL) |
| `port` | int | gRPC listen port |
| `mode` | enum | `first`, `middle`, or `last` |
| `layer_start` | int | Declared layer start |
| `layer_end` | int | Declared layer end |
| `sub_gguf_path` | path | Path to local sub-GGUF |
| `daemon_bin` | path | Path to `llama-nakshatra-worker` binary |
| `n_ctx` | int | Context length (default 256) |
| `n_threads` | int | CPU threads (default 8) |
| `n_gpu_layers` | int | GPU-offloaded layers (default max) |

**Validation**: `mode` must agree with position in sorted chain. First `layer_start` must be 0. Last `layer_end` must equal total_layers.

### 4. ClusterConfig

The full cluster topology as a YAML file.

| Field | Type | Description |
|-------|------|-------------|
| `model_id` | string | Human-readable model identifier |
| `hidden_size` | int | Expected hidden dimension |
| `num_blocks` | int | Total layer count |
| `wire_dtype` | string | "f16" (default) or "f32" |
| `workers` | list[WorkerConfig] | Ordered worker list |

**Validation**: `validate_cluster.py` performs all checks (contiguous partition, hidden_size consistency, mode agreement, Info reachability).

### 5. InferenceSession

A stateful sequence of inference steps identified by a session ID.

| Field | Type | Description |
|-------|------|-------------|
| `session_id` | string | UUID for this session |
| `created_at` | timestamp | Session start time |
| `prompt` | string | Input prompt |
| `n_ctx` | int | Context length |
| `prefix_length` | int | Tokens already in KV cache |
| `steps` | list[InferenceStep] | Ordered step history |
| `kv_state` | enum | `clean`, `warm`, `unknown` after failure |

**State transitions**:
```
CLEAN → (prefill) → WARM → (decode step) → WARM → (clear) → CLEAN
                                                    → (failure) → UNKNOWN
```

### 6. InferenceStep

One step in an inference session (one worker-chain walk producing one token).

| Field | Type | Description |
|-------|------|-------------|
| `session_id` | string | Parent session |
| `step_id` | string | Ordered step identifier (e.g., "0001") |
| `start_pos` | int | KV position for this step's first token |
| `keep_kv` | bool | Whether KV state persists after this step |
| `input_type` | enum | `token_ids` (worker 0) or `hidden_state` (middle/last) |
| `input_hash` | string | First 8 hex chars of SHA-256 of input payload |
| `output_hash` | string | First 8 hex chars of SHA-256 of output payload |
| `output_token_id` | int | Selected next token (last worker only) |
| `worker_layer_range` | string | `[start, end)` of the worker handling this step |
| `replayed` | bool | True if this was a cached/replayed response |

**Idempotency rule**: Repeated `(session_id, step_id)` → cached result returned, no state mutation.

### 7. DiagnosticRecord

Evidence attached to each important step in a chain run.

| Field | Type | Description |
|-------|------|-------------|
| `timestamp` | datetime | When the record was created |
| `step_id` | string | Which step this belongs to |
| `token_ids_in` | list[int] | Input token IDs (worker 0) or empty |
| `hidden_in_hash` | string | SHA-256 of hidden state input (middle/last) or empty |
| `hidden_out_hash` | string | SHA-256 of hidden state output |
| `logits_hash` | string | SHA-256 of logits (last worker) or empty |
| `selected_token_id` | int | Output token (last worker) or -1 |
| `kv_position` | int | KV position after decode |
| `layer_range` | string | Worker's `[start, end)` |
| `dtype` | string | Wire dtype |
| `shape` | string | Activation shape `batch × n_tokens × hidden_size` |

### 8. ModelMemoryReport

Per-run memory accounting for safety validation.

| Field | Type | Description |
|-------|------|-------------|
| `model_size_gb` | float | Full GGUF size |
| `slice_weight_gb` | float | This worker's weight size |
| `vram_total_gb` | float | GPU total VRAM |
| `vram_used_gb` | float | GPU VRAM after model load |
| `vram_free_gb` | float | Remaining VRAM |
| `kv_cache_estimate_gb` | float | Estimated KV cache size for n_ctx |
| `activation_buffer_gb` | float | Per-step activation buffer |
| `headroom_gb` | float | `vram_free_gb - kv_cache_estimate_gb - activation_buffer_gb` |
| `safe` | bool | `headroom_gb > 1.0` |

### 9. RollbackValidationRecord

Evidence that state restoration works or a clear failure report.

| Field | Type | Description |
|-------|------|-------------|
| `session_id` | string | Session under test |
| `pre_rollback_step_id` | string | Step before rollback trigger |
| `post_rollback_step_id` | string | Step after rollback + replay |
| `token_before` | int | Token produced before rollback |
| `token_after` | int | Token produced after rollback + replay |
| `match` | bool | `token_before == token_after` |
| `log_file` | path | Saved terminal output |
| `pass` | bool | Overall validation pass |

### 10. TransportTestRecord

Evidence that remote transport produces same results as localhost.

| Field | Type | Description |
|-------|------|-------------|
| `transport_type` | string | `localhost`, `ngrok_tcp`, or future |
| `endpoint` | string | Remote address used |
| `localhost_selected_token` | int | Token from localhost baseline |
| `remote_selected_token` | int | Token from remote run |
| `match` | bool | Tokens match |
| `failure_notes` | string | Transport errors (separate from inference errors) |
| `log_file` | path | Saved terminal output |

## Entity Relationships

```
FullModelBaseline 1 ──── compared_to ──── 1 InferenceSession
        │
        └─── validates ────► ModelSlice (1..N)
                                     │
                              assigned_to
                                     │
                                     ▼
                              WorkerConfig (1..N)
                                     │
                              grouped_in
                                     │
                                     ▼
                              ClusterConfig (1)
                                     │
                              produces
                                     │
                                     ▼
InferenceSession 1 ──── contains ────► InferenceStep (1..N)
        │                                       │
        │                                generates
        ▼                                       ▼
RollbackValidationRecord       DiagnosticRecord (1 per step)
                                      │
                              includes
                                      ▼
                              ModelMemoryReport (1 per worker)
                                      │
                              paired with
                                      ▼
                              TransportTestRecord
```
