#!/usr/bin/env bash
# Deploy DeathStarBench mediaMicroservices via Helm WITHOUT waiting for pods to be ready.
# Use this if images are slow to pull or Helm times out.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="${SCRIPT_DIR}/../deathstarbench-repo"
NAMESPACE="${NAMESPACE:-default}"

echo "=== Cloning DeathStarBench ==="
if [[ ! -d "${REPO_DIR}/.git" ]]; then
  git clone --depth 1 https://github.com/delimitrou/DeathStarBench.git "${REPO_DIR}"
fi

HELM_CHART="${REPO_DIR}/mediaMicroservices/helm-chart/mediamicroservices"
if [[ ! -f "${HELM_CHART}/Chart.yaml" ]]; then
  echo "Helm chart not found at ${HELM_CHART}. Check repo layout."
  exit 1
fi

echo "=== Installing mediaMicroservices via Helm (no wait) ==="
kubectl create namespace "${NAMESPACE}" 2>/dev/null || true
(cd "${HELM_CHART}" && helm dependency update)
helm upgrade --install mediamicroservices "${HELM_CHART}" \
  --namespace "${NAMESPACE}" \
  --set global.replicas=1 \
  --timeout=30m

echo ""
echo "Helm install complete. Pods are starting in the background."
echo "Watch progress: kubectl get pods -n ${NAMESPACE} -w"
echo "Check stuck pods: kubectl get pods -n ${NAMESPACE} | grep -E 'ContainerCreating|Init|ImagePull'"
echo ""
echo "Once pods are Running, expose nginx:"
echo "  kubectl expose deployment <nginx-deployment> --type=NodePort --port=8080 -n ${NAMESPACE}"
