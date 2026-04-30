#!/usr/bin/env bash
# One-time install: minikube, kubectl, helm, wrk2. Assumes Docker is installed.

set -e

echo "=== Checking Docker ==="
if ! command -v docker &>/dev/null; then
  echo "Docker not found. Install Docker Desktop and enable WSL2 integration."
  exit 1
fi
docker info >/dev/null 2>&1 || { echo "Docker daemon not reachable. Start Docker Desktop."; exit 1; }

echo "=== Installing Minikube ==="
if command -v minikube &>/dev/null; then
  echo "minikube already installed"
else
  curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
  sudo install minikube-linux-amd64 /usr/local/bin/minikube
  rm -f minikube-linux-amd64
fi

echo "=== Installing kubectl ==="
if command -v kubectl &>/dev/null; then
  echo "kubectl already installed"
else
  curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
  chmod +x kubectl
  sudo mv kubectl /usr/local/bin/
fi

echo "=== Installing Helm ==="
if command -v helm &>/dev/null; then
  echo "helm already installed"
else
  curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
fi

echo "=== Installing wrk2 ==="
WRK2_DIR="${HOME}/.local/wrk2"
if [ ! -x "${WRK2_DIR}/wrk" ]; then
  echo "Building wrk2 from source"
  mkdir -p "${WRK2_DIR}"
  if [ ! -d "${WRK2_DIR}/.git" ]; then
    git clone --depth 1 https://github.com/kinvolk/wrk2.git "${WRK2_DIR}"
  fi
  (cd "${WRK2_DIR}" && make -j4)
  sudo ln -sf "${WRK2_DIR}/wrk" /usr/local/bin/wrk2 2>/dev/null || true
  echo "If wrk2 not in PATH: export PATH=${WRK2_DIR}:$PATH"
else
  echo "wrk2 already built"
fi

echo "=== Python deps ==="
pip3 install --user -r requirements.txt 2>/dev/null || pip install --user -r requirements.txt || true

echo "=== Done. Next: ./setup/02-cluster.sh ==="
