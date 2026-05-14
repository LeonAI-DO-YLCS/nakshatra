# Implementation Plan: Nakshatra Personal Distributed Pipeline Inference

**Branch**: `001-personal-pipeline-inference` | **Date**: 2026-05-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-personal-pipeline-inference/spec.md`

## Summary

Build the first correct plain pipeline inference path for a GGUF model using patched llama.cpp. Start with the local Qwen3.5 4B GGUF, slice into contiguous layer ranges, prove localhost worker-chain correctness against a full-model baseline, add diagnostics and idempotency, validate local rollback, then test ngrok TCP transport and rebuildable Kaggle dual-GPU execution. No MTP, speculative decoding, or target Qwen3.6 27B execution in this feature.

## Technical Context

**Language/Version**: Python 3.9+, C++17, Bash

**Primary Dependencies**: llama.cpp (patched at pinned commit), gRPC/protobuf (grpcio, grpcio-tools), gguf-py (for sub-GGUF generation), PyYAML (cluster config), llama-cpp-python (vocab-only tokenizer in client)

**Storage**: GGUF model files on disk, YAML cluster configs, terminal execution logs under `docs/terminal-execution/`

**Testing**: Manual verification against full-model baseline (no pytest suite for Nakshatra v0.1+ scripts; the `tests/` directory is upstream Petals DHT tests)

**Target Platform**: Linux (local home PC with RTX 4090 Laptop GPU, CUDA), Kaggle notebook (Ubuntu, two Tesla T4 GPUs)

**Project Type**: Distributed inference engine — CLI-heavy gRPC worker daemon with Python orchestration

**Performance Goals**: Correct next-token output matching full-model baseline (correctness criterion, not throughput)

**Constraints**: 16 GB VRAM per GPU, ngrok TCP as first remote transport, contiguous layer partitions only, tied-embedding model support via `--keep-token-embd`

**Scale/Scope**: 3 workers max for small-model chain, 1 local GPU + 2 cloud T4 GPUs, Qwen3.5 4B (28-48 layers depending on architecture)

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Status | Evidence |
|-----------|--------|----------|
| I. Correctness Before Speed | PASS | FR-015/FR-017 mandate baseline comparison before acceptance; SC-001/SC-002 require matching token output |
| II. Plain Pipeline Inference Before MTP | PASS | FR-027 explicitly disables MTP; spec excludes speculative decoding, draft-based rollback |
| III. Rollback Is a Hard Gate | PASS | FR-022 requires rollback validation after localhost but before remote tests; spec US3 defines rollback scope without MTP/draft rollback |
| IV. Small Model Before Target Model | PASS | FR-003 pins Qwen3.5 4B GGUF as starting model; FR-028 forbids Qwen3.6 27B execution |
| V. One Variable at a Time | PASS | Implementation order (plan §10 steps) isolates build, slice, localhost, remote, transport as separate phases |
| VI. Reproducible Commands and Saved Logs | PASS | FR-019 mandates `docs/terminal-execution/` logs; FR-020 forbids secrets in logs |
| VII. Beginner-Friendly Operations | PASS | Quickstart requirement in deliverables; user constraint mandates one-step-at-a-time instructions |
| VIII. Local-First Validation | PASS | FR-014 requires localhost chain before any remote test; plan order enforces local→remote progression |
| IX. Kaggle Is Ephemeral | PASS | FR-025 mandates rebuildable-from-scratch instructions; Kaggle steps come after local validation |
| X. Transport Abstraction | PASS | FR-023 keeps transport separate from inference; FR-024 pins ngrok TCP as first target |
| XI. Pinned Versions and Clean Patching | PASS | FR-002 requires separate patched build + recorded base commit; research must address build location strategy |
| XII. Model Memory Safety | PASS | FR-021 mandates memory reporting per run; research must estimate VRAM for Qwen3.5 4B slices on T4 |
| XIII. Clear Acceptance Gates | PASS | SC-005 requires exact command, saved log, expected output, failure notes, pass/fail, next-step per milestone |
| XIV. No Silent Corruption | PASS | FR-013 mandates debug hashes/checksums; FR-012 mandates idempotency |
| XV. Idempotent Worker Protocol | PASS | FR-011 mandates `session_id`/`step_id` in protocol; FR-012 mandates cached replay behavior |
| XVI. Weighted Layer Splitting | PASS | Research must consider T4 holding output head; equal thirds not assumed for small model |
| XVII. Implementation Order | PASS | Plan steps 1-10 exactly match constitution order; steps 11-16 deferred to later features |
| XVIII. Documentation Is Part of Deliverable | PASS | All plan artifacts required (research, data-model, contracts, quickstart) |
| XIX. No Speculative Implementation Leaps | PASS | Phase 2 (tasks) not yet generated; no `/speckit.implement` allowed until all artifacts reviewed |
| XX. Operational Safety | PASS | FR-024 limits remote to ngrok TCP gRPC; FR-020 forbids secrets in logs |

**Gate Result**: ALL PASS. No violations to justify. Proceed to Phase 0.

## Project Structure

### Documentation (this feature)

```text
specs/001-personal-pipeline-inference/
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── worker-protocol.md
│   └── transport-interface.md
└── tasks.md             # Phase 2 output (NOT created by /speckit-plan)
```

### Source Code (repository root)

```text
# Existing Nakshatra code (preserved, not modified by this feature plan)
experiments/v0.0/
├── m4_patches/                  # 7 patch files for llama.cpp partial-load
├── partial_gguf.py              # Sub-GGUF generator
├── worker_daemon.cpp            # C++ daemon (stdin/stdout framed protocol)
├── m4_chain.cpp                 # Single-process chain validation (reference)
└── m5_findings.md/m6_findings.md # Prior milestone evidence

scripts/
├── worker.py                    # Python gRPC worker (spawns C++ daemon)
├── client.py                    # Chain-walking client
├── validate_cluster.py          # Pre-flight YAML + reachability check
├── generate.sh                  # Protobuf stub regeneration
├── start_cluster.sh             # 5-worker cluster launcher
├── stop_cluster.sh              # Worker killer
├── nakshatra_pb2.py             # Generated protobuf stubs (in scripts/)
├── nakshatra_pb2_grpc.py        # Generated gRPC stubs
└── cluster_*.yaml               # 8 cluster configs for various topologies

proto/
└── nakshatra.proto              # gRPC contract (v0.1 + v0.5 extensions)
```

**External build directory** (separate from Nakshatra repo and clean llama.cpp):

```text
~/LeonAI_DO/dev/llama.cpp-nakshatra/   # Git worktree at pinned base commit, patched
├── build-nakshatra-local/             # CMake build directory (CUDA)
│   └── bin/llama-nakshatra-worker     # Patched C++ daemon binary
└── ... (rest of llama.cpp source, patched)
```

**Structure Decision**: No new source directories in the Nakshatra repo. The patched llama.cpp lives in a **separate git worktree** `~/LeonAI_DO/dev/llama.cpp-nakshatra` to keep the clean upstream `~/LeonAI_DO/dev/llama.cpp` untouched. The `docs/terminal-execution/` directory in the Nakshatra repo receives all step logs.

**Implementation phases** (resolved in research.md §5):
- **P1**: Forward-only localhost chain + full-model baseline comparison. Client-side diagnostics only (`session_id`, `step_id`, hashes logged by `client.py`). No proto changes.
- **P2**: Non-MTP `Inference` stream idempotency validation. Exercises the existing `Inference` RPC and `worker.py` `_idem_cache` to prove FR-012 (cached replay) before rollback. Requires a one-time diagnostic script (created by quickstart step 12); no permanent code changes.
- **P3**: Rollback validation via Forward-based re-prefill (`keep_kv=False`). Validates that clearing KV and replaying produces the same output.
- **P4**: ngrok TCP transport test. Proves transport independence using the same Forward chain.
- **P5**: Kaggle dual-GPU small-model chain (rebuildable from scratch).
The `Inference` RPC already carries `session_id`/`step_id` in `proto/nakshatra.proto` and the idempotency cache already exists in `worker.py` (M0.5.2). No `ForwardRequest` proto changes are needed.

**Baseline method** (resolved in research.md §4): Uses `llama-server` with `--reasoning off` and `chat_template_kwargs.enable_thinking=false` to suppress Qwen3.5 reasoning mode, not plain `llama-cli`.

## Complexity Tracking

> No violations to justify. Constitution check passed cleanly on all 20 principles.
