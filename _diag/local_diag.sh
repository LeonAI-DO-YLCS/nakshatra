#!/usr/bin/env bash
set -u

PROJECT="${1:-$HOME/LeonAI_DO/dev/nakshatra}"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
OUTPUT_DIR="$PROJECT/docs/terminal-execution"
OUTPUT_FILE="${OUTPUT_DIR}/diag_${TIMESTAMP}.txt"

mkdir -p "${OUTPUT_DIR}"

echo "Starting diagnostic. Output will be saved to: ${OUTPUT_FILE}"

# Redirect all subsequent output to the file
exec > "${OUTPUT_FILE}" 2>&1

section() {
  echo
  echo "============================================================"
  echo "$1"
  echo "============================================================"
}

run() {
  echo
  echo "\$ $*"
  "$@" 2>&1 || true
}

section "LOCAL DIAGNOSTIC START"
echo "date: $(date -Is)"
echo "user: $(whoami)"
echo "home: $HOME"
echo "project: $PROJECT"
echo "output: $OUTPUT_FILE"

section "OS / WSL"
run uname -a
run lsb_release -a
run cat /etc/os-release
run cat /proc/version

section "CPU / RAM / DISK"
run nproc
run free -h
run df -h "$HOME"
run df -h "$PROJECT"
run lsblk

section "NVIDIA DRIVER / GPU"
run which nvidia-smi
run nvidia-smi
run nvidia-smi --query-gpu=name,memory.total,memory.free,memory.used,driver_version,cuda_version,pstate,power.draw,power.limit,temperature.gpu --format=csv

section "CUDA TOOLKIT"
run which nvcc
run nvcc --version

section "BUILD TOOLS"
for x in git cmake ninja make gcc g++ python3 pip3 uv pipx curl wget tar unzip pkg-config protoc go rustc cargo node npm pnpm; do
  echo
  echo "--- $x ---"
  command -v "$x" || true
  "$x" --version 2>&1 | head -n 3 || true
done

section "PYTHON PACKAGES"
python3 - <<'PY' 2>&1 || true
import importlib.util
mods = ["torch", "numpy", "grpc", "google.protobuf", "huggingface_hub", "transformers", "sentencepiece"]
for m in mods:
    spec = importlib.util.find_spec(m)
    print(f"{m}: {'FOUND' if spec else 'missing'}")
try:
    import torch
    print("torch.version:", torch.__version__)
    print("torch.cuda.is_available:", torch.cuda.is_available())
    if torch.cuda.is_available():
        print("torch.cuda.device_count:", torch.cuda.device_count())
        for i in range(torch.cuda.device_count()):
            p = torch.cuda.get_device_properties(i)
            print(f"cuda:{i} name={p.name} total_memory={p.total_memory/1024**3:.2f} GiB capability={p.major}.{p.minor}")
except Exception as e:
    print("torch check error:", repr(e))
PY

section "TUNNEL TOOLS"
for x in ngrok cloudflared; do
  echo
  echo "--- $x ---"
  command -v "$x" || true
  "$x" version 2>&1 | head -n 5 || true
done

section "NETWORK BASIC"
run ip addr
run ip route
run cat /etc/resolv.conf
run curl -sS --max-time 10 https://ifconfig.me
echo
run curl -sS --max-time 10 https://speed.cloudflare.com/meta
run curl -I --max-time 10 https://github.com
run curl -I --max-time 10 https://huggingface.co
run ping -c 4 1.1.1.1
run ping -c 4 8.8.8.8

section "PORTS / LISTENERS"
run ss -lntup

section "PROJECT REPO"
run pwd
run ls -lah "$PROJECT"
cd "$PROJECT" || exit 0
run git status --short
run git branch --show-current
run git rev-parse HEAD
run git remote -v
run git log -1 --oneline
run git submodule status
run find . -maxdepth 3 -type f | sort | sed -n '1,240p'

section "NAKSHATRA KEY FILES"
for f in \
  README.md \
  CLAUDE.md \
  pyproject.toml \
  proto/nakshatra.proto \
  scripts/client.py \
  scripts/worker.py \
  scripts/start_cluster.sh \
  experiments/v0.0/worker_daemon.cpp \
  experiments/v0.0/partial_gguf.py \
  experiments/v0.0/m4_chain.cpp \
  docs/m4-decode-patch-design.md \
  docs/v0.1-implementation-plan.md \
  docs/v0.5-design-lock.md
do
  echo
  echo "--- $f ---"
  if [ -f "$f" ]; then
    ls -lh "$f"
    sed -n '1,40p' "$f" 2>/dev/null || true
  else
    echo "MISSING"
  fi
done

section "PATCH FILES"
run find experiments -path '*patch*' -type f -maxdepth 5 -print

section "SPEC KIT STATE"
run specify version
run specify check
run find . -maxdepth 4 -path './.specify*' -o -path './specs*'

section "LLAMA.CPP NEARBY"
run ls -lah "$HOME/LeonAI_DO/dev"
run ls -lah "$HOME/LeonAI_DO/dev/llama.cpp"
run ls -lah "$HOME/llama.cpp"

section "LOCAL DIAGNOSTIC END"
