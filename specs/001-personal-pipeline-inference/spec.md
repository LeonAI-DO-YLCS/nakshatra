# Feature Specification: Nakshatra Personal Distributed Pipeline Inference

**Feature Branch**: `001-personal-pipeline-inference`

**Created**: 2026-05-14

**Status**: Draft

**Input**: User description: "Create the feature specification for Nakshatra personal distributed pipeline inference. Build the first correct plain pipeline inference path for a GGUF model using patched llama.cpp; start with a small local GGUF, prove localhost worker-chain correctness against a full-model baseline, add diagnostics and rollback validation, then test ngrok TCP and Kaggle dual-GPU small-model execution. Do not add implementation code or out-of-scope product, registry, marketplace, identity, tokenomics, Prithvi, OpenAI-compatible API, MTP, speculative decoding, target Qwen3.6 27B execution, or draft-based rollback scope."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Prove localhost distributed next-token inference (Priority: P1)

As the Nakshatra operator, I want to split a small GGUF model into contiguous worker-local
layer ranges and run a localhost worker chain so that I can prove plain distributed
pipeline inference works before any remote or speculative feature is attempted.

**Why this priority**: This is the first correctness gate. Without a localhost chain that
runs end-to-end and produces an accepted next-token result, remote transport, Kaggle, and
later MTP work would hide basic correctness failures.

**Independent Test**: From a clean documented state, run the local small-model chain with
first, middle, and final worker roles. Confirm that worker 0 accepts token IDs, middle
workers pass activations, the final worker returns logits or the selected next token, and
the run saves its log under `docs/terminal-execution/`.

**Acceptance Scenarios**:

1. **Given** the existing small GGUF model and a patched build recorded with its base
   commit, **When** the operator creates contiguous model slices and starts a localhost
   chain, **Then** every layer range is covered exactly once with no gaps or overlaps.
2. **Given** a prompt and fixed generation settings, **When** the localhost chain performs
   one next-token step, **Then** the first worker receives token IDs, middle workers
   receive and emit hidden-state activations, and the final worker produces logits or the
   selected next token.
3. **Given** the same prompt and settings, **When** the distributed next-token result is
   compared against the clean full-model baseline, **Then** the result passes the
   correctness rule in this specification or fails loudly with diagnostic evidence.

---

### User Story 2 - Detect mismatches before they become silent corruption (Priority: P2)

As the Nakshatra operator, I want worker protocol diagnostics, checksums, and idempotent
request behavior so that hidden-state, token, KV-position, or replay mistakes are visible
and do not silently mutate inference state.

**Why this priority**: A distributed chain can appear to run while forwarding corrupted
activations or double-applying a retried step. Diagnostics and idempotency are required
before rollback or remote execution can be trusted.

**Independent Test**: Repeat a request with the same `session_id` and `step_id` and verify
that the worker returns the cached result or fails clearly. Inspect the saved log and
confirm it includes the required identifiers, shape metadata, and useful hashes or
checksums.

**Acceptance Scenarios**:

1. **Given** a valid worker request, **When** the worker receives it, **Then** the request
   includes `session_id`, `step_id`, `start_pos`, `keep_kv`, layer range, dtype, tensor
   shape, and input hash.
2. **Given** a repeated request with the same `session_id` and `step_id`, **When** the
   worker handles it, **Then** the worker returns the cached result or fails clearly
   without mutating state twice.
3. **Given** a chain run, **When** diagnostics are reviewed, **Then** the log contains
   useful checks for token IDs, hidden-state bytes, logits or selected token, KV position,
   worker layer range, and `step_id`.

---

### User Story 3 - Validate safe rollback locally before remote tests (Priority: P3)

As the Nakshatra operator, I want local rollback behavior validated after plain pipeline
inference works so that retry and recovery semantics are safe before any remote or later
speculative decoding work.

**Why this priority**: Rollback correctness is the second project goal and a hard gate for
any future speculative decoding or MTP work. It must restore affected state instead of
leaving KV cache or worker state corrupted.

**Independent Test**: Run a local rollback validation scenario after the localhost chain
passes baseline comparison. Confirm that rollback restores the affected state or fails
with a clear explanation and keeps speculative decoding disabled.

**Acceptance Scenarios**:

1. **Given** a local inference session with KV state, **When** rollback validation is
   requested, **Then** the system verifies that affected KV and related worker state can
   be restored to the expected position.
2. **Given** rollback cannot be proven, **When** validation finishes, **Then** the feature
   reports failure clearly and does not enable speculative decoding or MTP.

---

### User Story 4 - Exercise small-model remote transport without changing inference logic (Priority: P4)

As the Nakshatra operator, I want to test the same small-model chain over ngrok TCP and a
rebuildable Kaggle dual-GPU worker setup so that remote transport is validated only after
local correctness is established.

**Why this priority**: Remote execution is necessary for the personal target topology, but
transport and ephemeral cloud behavior must not be mixed with early local correctness
work.

**Independent Test**: After local correctness and rollback checks pass, run the chain over
ngrok TCP and then on one Kaggle notebook with two Tesla T4 GPUs using the same small
model and saved step-by-step logs.

**Acceptance Scenarios**:

1. **Given** localhost correctness has passed, **When** the operator switches transport to
   ngrok TCP, **Then** inference behavior remains independent of tunnel choice and any
   transport failure is reported separately from inference correctness.
2. **Given** a fresh Kaggle notebook with two Tesla T4 GPUs, **When** the operator follows
   the rebuild instructions, **Then** GPU 0 can serve the middle slice and GPU 1 can serve
   the final slice plus output head for the small-model chain.
3. **Given** the remote small-model chain runs, **When** logs are reviewed, **Then** they
   contain reproducible commands, expected outputs, failure notes, and no secrets.

### Edge Cases

- A model slice layer range is missing, overlapping, out of order, or does not cover the
  model's full layer count.
- The final slice lacks required output-head data or cannot produce logits or a selected
  next token.
- Hidden-state dtype or tensor shape does not match the receiving worker's declared
  expectations.
- A repeated `session_id` and `step_id` would otherwise run twice and mutate KV state
  twice.
- KV position, `start_pos`, or `keep_kv` does not match the expected session history.
- A checksum mismatch occurs for token IDs, activation bytes, logits, selected token, or
  worker layer range.
- The patched build base commit is unknown or the patched build is confused with the
  clean upstream checkout.
- A terminal command emits a long unbounded log to the screen instead of saving it under
  `docs/terminal-execution/`.
- A log would expose ngrok, Cloudflare, Kaggle, Hugging Face, or other private tokens.
- ngrok TCP or another transport drops, reconnects, or exposes a non-minimal endpoint.
- Kaggle restarts, loses files, changes device assignment, or drops the tunnel.
- Available VRAM is insufficient after accounting for slice weights, KV cache,
  activation buffers, context length, and runtime overhead.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST inspect the current Nakshatra code and patch files before
  planning or changing the distributed inference path.
- **FR-002**: The system MUST keep the patched llama.cpp build separate from the clean
  upstream llama.cpp checkout and record the upstream base commit before patching.
- **FR-003**: The system MUST use a small GGUF model for this feature, starting with the
  existing local Qwen3.5 4B GGUF unless another small GGUF is explicitly selected and
  documented.
- **FR-004**: The system MUST create model slices by contiguous layer range for the small
  model.
- **FR-005**: The system MUST validate that the slice set covers the full model layer
  range exactly once, with no missing, duplicated, or overlapping layers.
- **FR-006**: The system MUST support first, middle, and final worker roles.
- **FR-007**: The first worker MUST accept token IDs and emit hidden-state activations.
- **FR-008**: Middle workers MUST accept hidden-state activations and emit hidden-state
  activations.
- **FR-009**: The final worker MUST accept hidden-state activations and produce logits or
  the selected next token.
- **FR-010**: Worker-local weights MUST stay on each worker; only activations and the
  minimum request metadata may cross worker boundaries during inference.
- **FR-011**: The worker protocol MUST include `session_id`, `step_id`, `start_pos`,
  `keep_kv`, layer range, dtype, tensor shape, and input hash.
- **FR-012**: Repeated requests with the same `session_id` and `step_id` MUST return a
  cached result or fail clearly without applying the same state mutation twice.
- **FR-013**: The system MUST emit useful debug hashes or checksums for token IDs,
  hidden-state bytes, logits or selected token, KV position, worker layer range, and
  `step_id`.
- **FR-014**: The system MUST run a localhost worker chain before any ngrok TCP or Kaggle
  worker-chain test.
- **FR-015**: The system MUST compare the distributed output against a clean full-model
  baseline using the correctness rule defined in this specification.
- **FR-016**: The baseline comparison MUST use the same model, prompt, context length,
  tokenization, and generation settings unless a difference is explicitly documented as
  part of the test.
- **FR-017**: The accepted correctness rule for this feature is: the selected next token
  ID from the distributed chain MUST match the selected next token ID from the clean
  full-model baseline; when logits are available, the distributed top-1 token MUST match
  the baseline top-1 token; when deterministic same-backend comparison is available,
  activation, logit, and KV-position checks MUST match exactly or fail; when backend
  nondeterminism prevents exact floating-point equality, the allowed tolerance and its
  evidence MUST be documented before the result is accepted.
- **FR-018**: The system MUST save reproducible logs for patch build, slice creation,
  localhost worker run, baseline comparison, diagnostics, rollback validation, ngrok TCP
  transport test, and Kaggle small-model chain test.
- **FR-019**: Every shell-based step MUST save full output under
  `docs/terminal-execution/` and terminal output MUST show only a short status plus the
  saved log path.
- **FR-020**: Logs MUST NOT contain ngrok tokens, Cloudflare tokens, Kaggle secrets,
  Hugging Face tokens, private credentials, or other secrets.
- **FR-021**: Model runs MUST report model size, VRAM use, context length, layer count,
  hidden size, KV-cache estimate, and worker memory headroom.
- **FR-022**: Local rollback behavior MUST be validated after localhost baseline
  comparison and before ngrok TCP or Kaggle worker-chain tests are treated as accepted.
- **FR-023**: The feature MUST keep transport concerns separate from inference behavior
  so the same correctness expectations apply across localhost, ngrok TCP, and future
  tunnel options.
- **FR-024**: The first remote transport target MUST be ngrok TCP for gRPC worker-chain
  testing.
- **FR-025**: Kaggle worker instructions MUST assume the notebook is ephemeral and can be
  rebuilt from scratch after restart, file loss, or tunnel loss.
- **FR-026**: The Kaggle small-model topology MUST use one Kaggle notebook with two Tesla
  T4 GPUs, with GPU 0 serving the middle slice and GPU 1 serving the final slice plus
  output head.
- **FR-027**: The feature MUST NOT enable speculative decoding or MTP.
- **FR-028**: The feature MUST NOT attempt target Qwen3.6 27B MTP model execution.
- **FR-029**: The feature MUST NOT introduce Sthambha registry, identity, marketplace,
  layer cache, tokenomics, Prithvi agent, voice, gateway, or OpenAI-compatible product
  API scope.
- **FR-030**: The feature MUST remain ready for a later plan phase to define the data
  model, contracts, quickstart, and task breakdown without requiring production code in
  the specification phase.

### Key Entities *(include if feature involves data)*

- **Full-Model Baseline Run**: A clean single-model reference result for one prompt and
  fixed generation settings; includes selected token, optional logits, model identity,
  context length, and saved log evidence.
- **Model Slice**: A worker-local subset of model data assigned to a contiguous layer
  range; includes layer start, layer end, role compatibility, model identity, and memory
  requirements.
- **Worker Role**: The worker's position in the chain: first, middle, or final. The role
  determines whether the worker receives token IDs, hidden-state activations, or produces
  final logits/selected token.
- **Inference Session**: A stateful sequence of requests identified by `session_id`, with
  ordered `step_id` values, KV position, and `keep_kv` behavior.
- **Activation Tensor**: The hidden-state payload crossing worker boundaries; includes
  dtype, shape, bytes, producer worker, consumer worker, and checksum.
- **Protocol Diagnostic Record**: Evidence attached to each important step, including
  token IDs, activation checksums, selected token or logits check, KV position, layer
  range, and `step_id`.
- **Rollback Validation Record**: Evidence that state can be restored to a known position
  or a clear failure report explaining why rollback is not accepted.
- **Transport Target**: A connection context such as localhost, ngrok TCP, or future
  tunnel option; transport identity must not change inference correctness expectations.
- **Model Memory Report**: Per-run report containing model size, VRAM use, context length,
  layer count, hidden size, KV-cache estimate, and worker memory headroom.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A localhost small-model worker chain completes at least one next-token
  inference step end-to-end with first, middle, and final worker roles represented.
- **SC-002**: The distributed chain's selected next token matches the clean full-model
  baseline selected next token for the accepted baseline prompt and settings.
- **SC-003**: If logits are produced, the distributed top-1 token matches the clean
  full-model baseline top-1 token for the accepted baseline prompt and settings.
- **SC-004**: Saved logs exist under `docs/terminal-execution/` for patch build, slice
  creation, localhost worker run, and baseline comparison before the localhost milestone
  is marked complete.
- **SC-005**: Each accepted milestone has an exact command or script, saved log, expected
  output, failure mode notes, pass/fail decision, and next-step recommendation.
- **SC-006**: At least one diagnostic record per worker-chain step includes enough
  information to identify token ID, activation, selected token or logits, KV-position,
  layer-range, or `step_id` mismatch.
- **SC-007**: Replaying a request with the same `session_id` and `step_id` returns a
  cached result or fails clearly, with no duplicate state mutation accepted.
- **SC-008**: A local rollback validation result is recorded and either passes with state
  restoration evidence or fails clearly while keeping speculative decoding and MTP
  disabled.
- **SC-009**: The ngrok TCP transport test is attempted only after localhost correctness
  and rollback validation evidence exists.
- **SC-010**: The Kaggle dual-GPU small-model chain is attempted only after the ngrok TCP
  test has documented transport behavior and the Kaggle rebuild steps are available.
- **SC-011**: No generated specification, checklist, or later plan artifact for this
  feature introduces MTP implementation, speculative decoding, target Qwen3.6 27B
  execution, Sthambha, Prithvi, tokenomics, marketplace, registry, identity, voice,
  gateway, or OpenAI-compatible product API scope.
- **SC-012**: A reviewer can determine from the saved artifacts whether the feature is
  ready for the next Spec Kit phase without reading implementation code.

## Assumptions

- The operator executes commands manually or through assistant-provided one-step-at-a-time
  runbooks; this specification does not require autonomous production execution.
- The starting small model is
  `~/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf` unless a
  later reviewed artifact explicitly chooses another small GGUF.
- The clean upstream llama.cpp checkout remains at `~/LeonAI_DO/dev/llama.cpp`, and the
  clean CUDA build remains at `~/LeonAI_DO/dev/llama.cpp/build-cuda-local`.
- The existing local baseline is the Qwen3.5 4B no-thinking `llama-server` result that
  passed at about 57 tokens/sec generation on 2026-05-14.
- A separate patched llama.cpp build location will be chosen during planning so the clean
  upstream checkout and build remain available for comparison.
- The first cloud resource is one Kaggle notebook with two Tesla T4 GPUs.
- The first remote tunnel target is ngrok TCP for gRPC worker-chain testing.
- Public tunnels expose only the minimum worker endpoint needed for the test and never
  arbitrary shell access.
