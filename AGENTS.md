<!-- SPECKIT START -->
For additional context about technologies to be used, project structure,
shell commands, and other important information, read the current plan
at specs/001-personal-pipeline-inference/plan.md
<!-- SPECKIT END -->

## Project

Nakshatra is **L2 (inference engine)** in a 4-layer stack. Read `docs/three-project-architecture.md` for boundaries. L3 (Sthambha: registry/identity) and L4 (Prithvi: consciousness/API) are separate repos. Do not add L3/L4 features here.

## Source layout

- `src/petals/` — upstream Petals library (preserved, MIT-licensed)
- `scripts/` — Nakshatra v0.1+ code: `worker.py`, `client.py`, `validate_cluster.py`
- `proto/nakshatra.proto` — gRPC contract; regenerate stubs with `bash scripts/generate.sh`
- `experiments/v0.0/` — patches, C++ daemon, proof-of-concept scripts, empirical findings
- `tests/` — Petals-layer tests (DHT swarm); not Nakshatra script tests

## Commands

```bash
# Generate protobuf stubs (required after proto changes)
bash scripts/generate.sh

# Validate cluster config without loading models
python scripts/validate_cluster.py --config scripts/cluster_5worker.yaml

# Run tests (requires DHT bootstrap; see .github/workflows/run-tests.yaml for full setup)
pytest tests -v

# Code style (CI enforces these exact versions)
black --check --diff --line-length 120 src/ tests/ scripts/
isort --check-only --profile black --line-length 120 src/ tests/ scripts/
```

## Critical gotchas

- **Kill workers with `lsof -ti:PORT | xargs kill -9`**, never `pkill -f scripts/worker.py`. pkill matches its own command line and self-terminates.
- **Linux home PC needs `loginctl enable-linger prithvi`** (one-time) so workers survive SSH disconnect.
- **Experiment logs are tracked in git** (`!experiments/**/*.log` in .gitignore).
- **GPU outputs are non-deterministic** by design (kernel-level). Use `--gpu-backend cpu` for bit-identical regression tests.
- **Protobuf stubs live in `scripts/`**, not in a `proto/` output directory.
- **Tied-embedding models** (Llama-3.2+) need `--keep-token-embd` on the last worker's `partial_gguf.py` invocation.
- **Black version 22.3.0, isort 5.10.1** — CI pins these exactly.
- **Sub-GGUF layer ranges** must form a contiguous `[0, num_blocks)` partition with no gaps. First worker: `mode: first`, last: `mode: last`, intermediates: `middle`.

## Style

- Python: line length 120, Black 22.3.0, isort 5.10.1 with `profile=black`
- GGUF metadata keys: `nakshatra.layer_range_start`, `nakshatra.layer_range_end`
- gRPC service: package `nakshatra.v0_1`
