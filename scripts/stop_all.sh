#!/usr/bin/env bash
# Stop local DeathStarBench data collection and workload helpers.

set -e

echo "=== Stopping Python exporters (cpu_exporter.py, memory_exporter.py) ==="
pkill -f "cpu_exporter.py" 2>/dev/null || true
pkill -f "memory_exporter.py" 2>/dev/null || true

echo "=== Stopping wrk / wrk2 workload processes (if any) ==="
pkill -f "wrk2-api/review/compose" 2>/dev/null || true
pkill -f "wrk2 " 2>/dev/null || true
pkill -f " wrk " 2>/dev/null || true

echo "=== Stopping kubectl port-forwards (Prometheus, services) ==="
pkill -f "kubectl port-forward" 2>/dev/null || true

echo "=== Done. If collect_1000.sh is still running in a terminal, press Ctrl+C there. ==="

