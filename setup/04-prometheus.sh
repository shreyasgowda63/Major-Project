#!/usr/bin/env bash
# Deploy Prometheus and scrape kubelet/cAdvisor for container_memory_working_set_bytes.

set -e

NAMESPACE="${NAMESPACE:-default}"
PROM_NS=prometheus

echo "=== Adding Helm repo (Prometheus community) ==="
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>/dev/null || true
helm repo update

echo "=== Installing Prometheus (no Grafana/Alertmanager for minimal setup) ==="
kubectl create namespace "${PROM_NS}" 2>/dev/null || true
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  --namespace "${PROM_NS}" \
  --set prometheus.prometheusSpec.serviceMonitorSelectorNilUsesHelmValues=false \
  --set prometheus.prometheusSpec.podMonitorSelectorNilUsesHelmValues=false \
  --set grafana.enabled=false \
  --set alertmanager.enabled=false \
  --set prometheus-node-exporter.enabled=true \
  --wait --timeout=5m 2>/dev/null || helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  --namespace "${PROM_NS}" \
  --set grafana.enabled=false \
  --set alertmanager.enabled=false \
  --wait --timeout=10m

echo "=== Port-forward Prometheus to localhost:9090 (run in background or separate terminal) ==="
echo "  kubectl port-forward -n ${PROM_NS} svc/prometheus-kube-prometheus-prometheus 9090:9090"
echo "Prometheus installed. Start port-forward and set PROMETHEUS_URL=http://localhost:9090 in config.env"
