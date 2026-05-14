# Worker Protocol Contract

**Feature**: 001-personal-pipeline-inference  
**Service**: `nakshatra.v0_1.Nakshatra` (defined in `proto/nakshatra.proto`)  
**Transport**: gRPC over TCP

## RPC Surface

### 1. Info — Capability Handshake

```
rpc Info(InfoRequest) returns (InfoResponse);
```

**Purpose**: Called once by the client during chain setup. Returns the worker's identity, capabilities, and layer range. Stateless, non-mutating.

**Request**: Empty (`InfoRequest {}`)

**Response fields** (`InfoResponse`):

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `protocol_version` | string | Yes | Semver, e.g. "0.1.0" |
| `backend` | string | Yes | e.g. "llamacpp-cuda" |
| `model_id` | string | Yes | e.g. "qwen3.5-4b-q8" |
| `model_content_hash` | bytes | No | SHA-256 of source full GGUF |
| `layer_start` | int32 | Yes | First block index (inclusive) |
| `layer_end` | int32 | Yes | One-past-last block index |
| `hidden_size` | int32 | Yes | Model embedding dimension |
| `wire_dtype` | string | Yes | "f16" or "f32" |
| `kv_cache_tokens_free` | int32 | Yes | Available KV cache slots |
| `has_token_embd` | bool | Yes | True if worker has token embedding |
| `has_lm_head` | bool | Yes | True if worker has output head |
| `protocol_capabilities` | repeated string | No | Extensions: "streaming", "rpc_push", "idempotency_cache", "recovery_replay" |

**Error conditions**:
- Worker not initialized → `UNAVAILABLE`
- Daemon subprocess dead → `INTERNAL`

### 2. Forward — Single Decode Step

```
rpc Forward(ForwardRequest) returns (ForwardResponse);
```

**Purpose**: Execute one forward pass across this worker's layer range. Stateless per call (KV state managed externally via `keep_kv` flag).

**Request fields** (`ForwardRequest`):

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `hidden_in` | bytes | Yes | Raw payload. Token IDs (if `has_token_ids=true`) or float32 hidden states |
| `batch` | int32 | Yes | Batch size (typically 1) |
| `n_tokens` | int32 | Yes | Number of tokens in payload |
| `has_token_ids` | bool | Yes | True for worker 0 (token ID input), false for middle/last (hidden state input) |
| `keep_kv` | bool | Yes | True to preserve KV cache (streaming), false to clear (prefill) |
| `start_pos` | int32 | Yes | Position of first token in KV cache |

**Response fields** (`ForwardResponse`):

| Field | Type | Description |
|-------|------|-------------|
| `hidden_out` | bytes | Raw bytes. If mode=first/middle: float32 hidden states `[n_tokens * hidden_size]`. If mode=last: 4 type bytes + 4 token_id bytes |

**Output format for `hidden_out`**:
- **Mode=first/middle**: `float32[n_tokens * hidden_size]` in little-endian. The daemon strips the 4-byte rtype prefix from its response.
- **Mode=last**: 4-byte rtype (int32, value 1 = TOKEN_DECODE) + 4-byte top_token_id (int32). Worker strips rtype and returns just the 4-byte token_id in `hidden_out`.

**Error conditions**:
- Payload size mismatch with `n_tokens × hidden_size × sizeof(float32)` → `INVALID_ARGUMENT`
- Daemon decode failure → `INTERNAL`
- Mode mismatch (token IDs sent to middle/last worker) → `INVALID_ARGUMENT`

### 3. Inference — Streaming Decode (Deferred to P2)

```
rpc Inference(stream InferenceStep) returns (stream InferenceStep);
```

**Purpose**: Bidirectional stream for multi-step sessions with persistent KV state. Carries `session_id` and `step_id` for idempotency. Deferred to P2 (non-MTP idempotency), and later available for MTP and streaming phases.

## Framed Daemon Protocol (stdin/stdout)

The Python worker communicates with the C++ daemon (`llama-nakshatra-worker`) via a binary framed protocol over stdin/stdout.

### Request Frame (LE)

```
┌────────────┬────────────┬────────────┬────────────┬───────────────┬─────────────────┐
│ cmd (u32)  │ n_tokens   │ start_pos  │ flags(u32) │ payload_bytes │ payload         │
│            │ (u32)      │ (u32)      │            │ (u32)         │ (bytes)         │
└────────────┴────────────┴────────────┴────────────┴───────────────┴─────────────────┘
  4 bytes      4 bytes      4 bytes      4 bytes       4 bytes       payload_bytes
```

**Commands**:

| cmd | Name | Payload In | Payload Out |
|-----|------|-----------|-------------|
| 1 | `TOKEN_DECODE` | `int32 token_ids[n_tokens]` | Worker 0/middle: `float32 hidden[n_tokens*hidden_size]`. Last worker: `int32 rtype + int32 top_token` |
| 2 | `EMBD_DECODE` | `float32 hidden[n_tokens*hidden_size]` | Same as TOKEN_DECODE |
| 3 | `INFO` | empty | `int32[6]`: layer_start, layer_end, hidden_size, has_token_embd, has_lm_head, n_vocab |

**Flags**:
- Bit 0 (`0x1`): `keep_kv` — skip KV cache clear before decode

### Response Frame (LE)

```
┌───────────────┬───────────────────┬─────────────────┐
│ status (u32)  │ payload_bytes(u32)│ payload (bytes) │
└───────────────┴───────────────────┴─────────────────┘
  4 bytes        4 bytes             payload_bytes
```

**Status codes**:
- 0: OK
- Non-zero: error (daemon will write error message to stderr)

## Layer Range Contract

Every worker in a chain MUST:

1. Report `[layer_start, layer_end)` via `Info` that matches its sub-GGUF metadata
2. Form a contiguous partition with other workers: worker[i].layer_end == worker[i+1].layer_start
3. Worker[0].layer_start MUST be 0
4. Final worker's layer_end MUST equal `num_blocks`
5. Worker[0] MUST report `has_token_embd == True`
6. Final worker MUST report `has_lm_head == True`

## Activation Tensor Contract

Hidden-state activations crossing worker boundaries:

| Property | Value |
|----------|-------|
| Dtype | float32 (f32) by default. float16 (f16) for `wire_dtype=f16` |
| Shape | `[batch, n_tokens, hidden_size]` |
| Encoding | Raw bytes in little-endian, row-major |
| Size (bytes) | `n_tokens × hidden_size × sizeof(dtype)` |
| Producer | Worker[i] after running its layer range |
| Consumer | Worker[i+1]'s Forward/Inference RPC |

## Idempotency and Diagnostics Strategy

**Phased strategy (adopted)**:
- **P1**: `Forward` RPC only — stateless, no proto changes, client-side diagnostics.
- **P2**: Non-MTP `Inference` stream path — exercises existing `_idem_cache`. Validated via a diagnostic script (one-time, not permanent code).
- **P3**: Rollback validation via Forward re-prefill.
- **P4**: ngrok TCP transport via Forward.
- **P5**: Kaggle dual-GPU chain via Forward.
`ForwardRequest` is NOT extended with `session_id`/`step_id`.

### P1 — Client-Side Diagnostics (using Forward)

The `ForwardRequest` proto message intentionally lacks `session_id` and `step_id`. This is handled client-side:

1. **Client generates** `session_id` (UUID) when a chain session begins
2. **Client assigns** incrementing `step_id` per chain step
3. **Client computes** `input_hash` = SHA-256 (first 8 hex chars) of the payload sent to each worker
4. **Client computes** `output_hash` = SHA-256 (first 8 hex chars) of each worker's response
5. **Client logs** to `docs/terminal-execution/`:
   - `session_id`, `step_id`, `worker_id`, `worker_layer_range`
   - `start_pos`, `keep_kv`, `has_token_ids`
   - `input_hash`, `output_hash`, `selected_token_id` (last worker only)
   - `replay_flag` (true if this step was a replayed attempt)

No changes to `ForwardRequest`, `ForwardResponse`, `worker.py`, or the C++ daemon.

### P2 — Worker-Side Idempotency Validation (using Inference)

After P1 passes, P2 switches from `Forward` to `Inference` bidi streaming for idempotency validation. The `InferenceStep` proto message already has:

| Field | Type | Description |
|-------|------|-------------|
| `session_id` | string | Stable across the stream |
| `step_id` | string | Idempotency key for retries |
| `prefix_length` | int32 | Tokens already in KV cache |
| `payload` (oneof) | `token_ids`, `hidden_state`, `logits`, or `error` | Discriminated payload |

The existing `worker.py` `_idem_cache` (dict keyed by `(session_id, step_id)`) handles replay. This requires no proto changes — the `Inference` RPC and `InferenceStep` message already exist in `proto/nakshatra.proto`.

## Idempotency Contract

For the plain pipeline feature (using `Forward` RPC), idempotency is enforced client-side:

- Client assigns `(session_id, step_id)` to each chain step
- Client logs `input_hash` and `output_hash` for each step
- If a gRPC call fails, client replays with same `(session_id, step_id)` and `keep_kv=False` (re-prefill)
- Worker-side idempotency via `Inference` streaming RPC is reserved for later

## Diagnostics Contract

Every worker-chain step MUST log:

| Diagnostic | Source | When |
|-----------|--------|------|
| `session_id` | Client-generated UUID | Every chain step |
| `step_id` | Client-generated counter | Every chain step |
| `start_pos` | Client computed | Every `Forward` call |
| `keep_kv` | Client decision | Every `Forward` call |
| `input_hash` | Client computed (SHA-256 first 8 hex) | Before each `Forward` call |
| `output_hash` | Client computed | After each `Forward` response |
| `worker_layer_range` | Worker `Info` response | Once per chain setup |
| `hidden_size` | Worker `Info` response | Once per chain setup |
| `dtype` | Worker `Info` response | Once per chain setup |
| `selected_token_id` | Client (from last worker response) | After each chain step |
| `replay_flag` | Client boolean | After each replay attempt |

All diagnostics saved to `docs/terminal-execution/` log files.
