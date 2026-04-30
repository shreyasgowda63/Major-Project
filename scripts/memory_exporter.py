#!/usr/bin/env python3
"""
Poll kubectl top pods every SAMPLE_INTERVAL seconds; write timestamp, pod, memory_bytes to CSV.
Memory in bytes (converted from kubectl top output like '128Mi', '1Gi', etc.).
"""
import os
import subprocess
import sys
import time
from datetime import datetime, timezone

NAMESPACE = os.environ.get("NAMESPACE", "default")
SAMPLE_INTERVAL = int(os.environ.get("SAMPLE_INTERVAL", "5"))
DATA_DIR = os.environ.get("DATA_DIR", "./data")


def parse_memory(s: str) -> float:
    """Convert kubectl top output (e.g. '128Mi', '1Gi', '512Ki') to bytes."""
    s = (s or "0").strip()
    if not s or s == "Mi" or s == "Gi" or s == "Ki":
        return 0.0
    
    # Handle different units
    if s.endswith("Ki"):
        return float(s[:-2].strip() or 0) * 1024
    elif s.endswith("Mi"):
        return float(s[:-2].strip() or 0) * 1024 * 1024
    elif s.endswith("Gi"):
        return float(s[:-2].strip() or 0) * 1024 * 1024 * 1024
    elif s.endswith("Ti"):
        return float(s[:-2].strip() or 0) * 1024 * 1024 * 1024 * 1024
    else:
        # Assume bytes if no unit
        try:
            return float(s)
        except ValueError:
            return 0.0


def get_pod_metrics():
    """Return list of (pod_name, memory_bytes)."""
    result = subprocess.run(
        ["kubectl", "top", "pods", "-n", NAMESPACE, "--no-headers"],
        capture_output=True,
        text=True,
        timeout=30,
    )
    if result.returncode != 0:
        return []
    rows = []
    for line in result.stdout.strip().splitlines():
        parts = line.split()
        if len(parts) >= 3:
            pod = parts[0]
            # parts[1] is CPU, parts[2] is memory
            memory_str = parts[2]
            memory_bytes = parse_memory(memory_str)
            rows.append((pod, memory_bytes))
    return rows


def main():
    os.makedirs(DATA_DIR, exist_ok=True)
    out_path = os.path.join(DATA_DIR, "memory.csv")
    with open(out_path, "w") as f:
        f.write("timestamp,pod,memory_bytes\n")
    print(f"Writing memory metrics to {out_path} every {SAMPLE_INTERVAL}s (Ctrl+C to stop).", file=sys.stderr)
    while True:
        try:
            ts = datetime.now(timezone.utc).isoformat(timespec="seconds")
            for pod, mem in get_pod_metrics():
                with open(out_path, "a") as f:
                    f.write(f"{ts},{pod},{mem:.0f}\n")
        except Exception as e:
            print(e, file=sys.stderr)
        time.sleep(SAMPLE_INTERVAL)


if __name__ == "__main__":
    main()
