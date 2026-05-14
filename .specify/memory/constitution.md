
<!--
Sync Impact Report
Version change: unversioned template → 1.0.0
Modified principles:
- Template placeholders replaced with 20 binding principles:
  Correctness Before Speed; Plain Pipeline Inference Before MTP; Rollback Is a Hard Gate;
  Small Model Before Target Model; One Variable at a Time; Reproducible Commands and
  Saved Logs; Beginner-Friendly Operations; Local-First Validation; Kaggle Is Ephemeral;
  Transport Abstraction; Pinned Versions and Clean Patching; Model Memory Safety;
  Clear Acceptance Gates; No Silent Corruption; Idempotent Worker Protocol;
  Weighted Layer Splitting; Implementation Order; Documentation Is Part of the Deliverable;
  No Speculative Implementation Leaps; Operational Safety.
Added sections:
- Scope, Boundaries, and Fixed Facts
- Documentation, Validation, and Evidence
Removed sections:
- Template placeholder comments and example text
Templates requiring updates:
- .specify/templates/plan-template.md — reviewed; no file change made
- .specify/templates/spec-template.md — reviewed; no file change made
- .specify/templates/tasks-template.md — reviewed; no file change made
Follow-up TODOs:
- None
-->
# Nakshatra Constitution

## Core Principles

### I. Correctness Before Speed
Every distributed change MUST first prove mathematical correctness against a known
single-machine baseline. Distributed outputs MUST match the reference in the areas
that matter for correctness: hidden-state handoff, logits, token IDs, KV-cache state,
and rollback behavior. Speed work without a passing correctness baseline is not
acceptable.

### II. Plain Pipeline Inference Before MTP
Nakshatra MUST implement ordinary next-token distributed pipeline inference before it
implements or depends on Multi-Token Prediction (MTP). MTP is a later feature, not the
first milestone. If plain pipeline inference is not correct across local and Kaggle
workers, MTP MUST remain disabled.

### III. Rollback Is a Hard Gate
Speculative decoding MUST NOT be enabled unless rollback correctness is proven.
Rollback MUST restore every affected state, including the normal attention KV cache and
any recurrent or hybrid model state. If rollback cannot be proven, MTP MUST remain
disabled.

### IV. Small Model Before Target Model
All distributed mechanics MUST be validated first with the existing local Qwen3.5 4B
GGUF or another small GGUF. The target Qwen3.6 27B MTP model MUST NOT be attempted until
the small-model chain passes both local and remote tests.

### V. One Variable at a Time
Nakshatra MUST never change model, quantization, layer split, transport, worker code,
and decoding algorithm in the same step. Every milestone MUST answer one clear yes/no
question. If a result is ambiguous, the step is invalid and MUST be repeated in a more
isolated form.

### VI. Reproducible Commands and Saved Logs
Every shell-based step MUST be reproducible and save its full output under
`docs/terminal-execution/`. Terminal output SHOULD only show a short status and the
saved log path. Long outputs MUST NOT be printed directly. Secrets, ngrok tokens,
Cloudflare tokens, Kaggle secrets, Hugging Face tokens, and private credentials MUST
never be logged.

### VII. Beginner-Friendly Operations
All runbooks, quickstarts, and tasks MUST use plain English, short explanations, exact
commands, expected outputs, and what to do if the step fails. The user is the executor
and the assistant is acting as PM/engineer, so instructions MUST be one step at a time.

### VIII. Local-First Validation
Before using Kaggle, every feature MUST be tested locally where possible:
1. clean upstream llama.cpp build
2. local llama-server smoke test
3. local small-model metadata inspection
4. local patched llama.cpp build
5. localhost worker chain
6. localhost hidden-state handoff
7. localhost rollback tests

### IX. Kaggle Is Ephemeral
Kaggle MUST be treated as a temporary worker, not a durable server. Scripts MUST assume
the notebook can restart, lose files, or drop tunnels. Cloud workers MUST be easy to
rebuild from scratch. The real cloud topology is one Kaggle notebook with two Tesla T4
GPUs: GPU 0 is the middle model slice, and GPU 1 is the final model slice plus the
output head and later MTP heads.

### X. Transport Abstraction
Nakshatra MUST NOT assume Tailscale. The initial transport target is ngrok TCP for gRPC
tests. Cloudflare Tunnel MAY be considered later only if it supports the required gRPC
transport mode. Transport code MUST stay separate from inference logic.

### XI. Pinned Versions and Clean Patching
Keep a clean upstream llama.cpp checkout separate from patched builds. Pin llama.cpp
commits before applying Nakshatra patches, and record the base commit hash in docs and
logs. Do not patch unknown moving targets without recording the base commit. The local
upstream path and clean CUDA build path are fixed project facts, not assumptions.

### XII. Model Memory Safety
Every model run MUST report model size, VRAM use, context length, layer count, hidden
size, KV-cache estimate, and worker memory headroom. Do not assume a 27B model fits just
because aggregate VRAM is 48 GB. Each 16 GB card MUST have enough room for its shard,
KV cache, activation buffers, and runtime overhead.

### XIII. Clear Acceptance Gates
A milestone is complete only when it has:
- exact command or script
- saved log
- expected output
- failure mode notes
- pass/fail decision
- next-step recommendation

### XIV. No Silent Corruption
Distributed inference MUST include debug hashes or checksums where useful: input token
IDs, hidden-state bytes, logits or selected token IDs, KV position, worker layer range,
and request `step_id`. Silent mismatch is worse than a loud crash. A mismatch MUST fail
clearly instead of mutating state in silence.

### XV. Idempotent Worker Protocol
Worker requests MUST include `session_id`, `step_id`, `start_pos`, `keep_kv`, layer
range, dtype, shape, and input hash. Repeated requests with the same `session_id` and
`step_id` MUST return the cached result or fail clearly. The same logical step MUST NOT
run twice and mutate state twice.

### XVI. Weighted Layer Splitting
Layer splits MUST be measured, not assumed. The local RTX 4090 Laptop GPU is faster
than a T4, and the final T4 must also hold the output head and later MTP heads. Equal
thirds are not the default. Use the split that respects actual memory and latency
headroom.

### XVII. Implementation Order
The project MUST follow this order:
1. local environment and clean llama.cpp baseline
2. Spec Kit artifacts
3. inspect current Nakshatra code and patches
4. build patched llama.cpp locally
5. create small-model partial GGUFs
6. run localhost worker chain
7. compare against full-model baseline
8. add worker protocol diagnostics
9. test local rollback
10. test ngrok TCP transport
11. run Kaggle dual-GPU small-model chain
12. run target model without MTP
13. test MTP in stock llama.cpp or reference backend
14. add DraftBatch protocol
15. prove distributed rollback with drafts
16. enable MTP only after rollback passes

Each step MUST answer one clear yes/no question. No later step may begin until the
current step's evidence exists.

### XVIII. Documentation Is Part of the Deliverable
Every important decision MUST be documented in the relevant Spec Kit artifact or docs
file. Research claims MUST include a source or a measured local result. If the evidence
is not documented, the claim is not finished.

### XIX. No Speculative Implementation Leaps
Do not run `/speckit.implement` until constitution, spec, plan, research, data model,
contracts, quickstart, and tasks are reviewed. Do not write production code before the
tasks are accepted. The repository MUST move through the Spec Kit workflow in order.

### XX. Operational Safety
No public tunnel may expose arbitrary shell access. Workers MUST expose only the
minimum gRPC or HTTP endpoint needed for the test. Secrets MUST be provided manually by
the user in their private environment and MUST never be pasted into logs.

## Scope, Boundaries, and Fixed Facts

Nakshatra is the inference engine layer for this repository. Its mission is to build a
working personal distributed inference engine that can run a large GGUF language model
across one local 16 GB RTX 4090 Laptop GPU and one Kaggle notebook containing two 16 GB
NVIDIA T4 GPUs. The first goal is correct plain pipeline inference. The second goal is
safe rollback. The third goal is MTP-based latency hiding.

This repository MUST stay focused on patched llama.cpp, partial GGUF loading, worker
daemons, gRPC activation passing, pipeline parallel inference, KV reuse, rollback
validation, and later MTP. It MUST NOT absorb Sthambha registry, identity, peer
marketplace, layer cache, tokenomics, Prithvi agent, voice, gateway, or OpenAI-compatible
product API work.

Fixed project facts:
- Local project path: `~/LeonAI_DO/dev/nakshatra`
- Local upstream llama.cpp path: `~/LeonAI_DO/dev/llama.cpp`
- Local clean llama.cpp CUDA build path: `~/LeonAI_DO/dev/llama.cpp/build-cuda-local`
- Local smoke-test model:
  `~/LeonAI_DO/models/gguf/unsloth/Qwen3.5-4B-GGUF/Qwen3.5-4B-UD-Q8_K_XL.gguf`
- Current local baseline (2026-05-14): `llama-server` Qwen3.5 4B no-thinking response
  passed at about 57 tokens/sec generation.
- Cloud resource: one Kaggle notebook with two Tesla T4 GPUs.
- Preferred first tunnel: ngrok TCP.
- Output log folder: `docs/terminal-execution/`

## Documentation, Validation, and Evidence

- The required validation path is local-first: clean upstream build → local smoke test →
  local metadata inspection → local patched build → localhost worker chain → full-model
  baseline comparison → worker diagnostics → local rollback tests → ngrok TCP tests →
  Kaggle dual-GPU small-model chain → target model without MTP → MTP in stock llama.cpp
  or reference backend → DraftBatch protocol → rollback with drafts → enable MTP only
  after rollback passes.
- No `/speckit.implement` run is allowed until the constitution, spec, plan, research,
  data model, contracts, quickstart, and tasks have all been reviewed.
- Every important decision MUST live in a Spec Kit artifact or docs file. Measured local
  results and cited sources are required for claims about performance, correctness, or
  model behavior.
- Every shell-based step MUST save full output under `docs/terminal-execution/`, and the
  terminal summary MUST point to the saved log path.
- Runbooks, quickstarts, and tasks MUST stay beginner-friendly and one-step-at-a-time.
- Any result that cannot be reproduced and logged is not an accepted result.

## Governance

This constitution supersedes README.md, AGENTS.md, CLAUDE.md, specs, plans, and task
lists whenever those documents conflict inside the Nakshatra repository. External docs
may be informative, but they are not binding here.

Amendments require a written rationale, the affected principle or section, a version
bump, and an updated date. Versioning policy:
- MAJOR: principle removals or redefinitions, or any backward-incompatible governance
  change
- MINOR: new principle or materially expanded guidance
- PATCH: clarifications, wording fixes, and other non-semantic refinements

Compliance review expectations:
- Every Spec Kit artifact and milestone plan MUST check the constitution before work
  starts.
- Any exception to a principle MUST be temporary, documented, and paired with a rollback
  plan.
- The final `Version` / `Ratified` / `Last Amended` line MUST always match the current
  document state.

**Version**: 1.0.0 | **Ratified**: 2026-05-14 | **Last Amended**: 2026-05-14
