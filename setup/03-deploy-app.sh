#!/usr/bin/env bash
# Deploy DeathStarBench mediaMicroservices via Helm from the official repo.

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

echo "=== Installing mediaMicroservices via Helm ==="
echo "Note: This can take 15-30 minutes. Many images need to be pulled."
echo "Watch progress: kubectl get pods -n ${NAMESPACE} -w"
kubectl create namespace "${NAMESPACE}" 2>/dev/null || true
(cd "${HELM_CHART}" && helm dependency update)
helm upgrade --install mediamicroservices "${HELM_CHART}" \
  --namespace "${NAMESPACE}" \
  --set global.replicas=1 \
  --wait --timeout=30m || {
  echo ""
  echo "Helm install timed out or failed. Checking pod status..."
  echo "Pods still starting:"
  kubectl get pods -n "${NAMESPACE}" | grep -E "ContainerCreating|Init|Pending" || true
  echo ""
  echo "If pods are stuck pulling images, check:"
  echo "  1. kubectl describe pod <pod-name> -n ${NAMESPACE} | grep -A5 Events"
  echo "  2. Images may need to be built locally (DeathStarBench provides Dockerfiles)"
  echo "  3. Or continue without --wait: helm upgrade --install ... (remove --wait flag)"
  exit 1
}

echo "=== Exposing nginx (front-end) for wrk2 ==="
NGINX_DEPLOY="$(kubectl get deploy -n "${NAMESPACE}" -o name 2>/dev/null | grep -i nginx | head -1)"
if [[ -n "$NGINX_DEPLOY" ]]; then
  kubectl expose "${NGINX_DEPLOY}" --type=NodePort --port=8080 -n "${NAMESPACE}" 2>/dev/null || true
  echo "Get URL: minikube service $(basename ${NGINX_DEPLOY}) -n ${NAMESPACE} --url"
else
  echo "No nginx deployment found; you may need to expose the front-end service manually."
fi
echo "Deploy done. Next: ./setup/04-prometheus.sh"
