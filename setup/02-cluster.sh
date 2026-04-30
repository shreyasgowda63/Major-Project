#!/usr/bin/env bash
# Start Minikube (Docker driver) and enable metrics-server for kubectl top.

set -e

echo "=== Starting Minikube (Docker driver) ==="
if minikube status 2>/dev/null | grep -q "Running"; then
  echo "Minikube already running."
else
  minikube start --driver=docker --cpus=4 --memory=3737
fi

echo "=== Enabling metrics-server ==="
minikube addons enable metrics-server

echo "=== Waiting for metrics-server to be ready ==="
kubectl wait --for=condition=Available deployment/metrics-server -n kube-system --timeout=120s 2>/dev/null || true
sleep 10
echo "Cluster ready. Next: ./setup/03-deploy-app.sh"
