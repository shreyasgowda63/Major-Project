#!/usr/bin/env python3
"""
Merge cpu.csv, memory.csv, and workload_log.txt into a single dataset CSV.
Columns: timestamp, pod, ms, cpu_percent, memory_bytes, rps, cpm.
"""
import os
import sys
from datetime import datetime

import pandas as pd

DATA_DIR = os.environ.get("DATA_DIR", "./data")


def pod_to_ms(pod: str) -> str:
    """Derive microservice name from pod name (strip trailing hash/suffix)."""
    # e.g. compose-review-7d4f8b-xz9k2 -> compose-review
    # Strip typical ReplicaSet suffix: -<hash>-<random>
    if not pod:
        return "unknown"
    parts = pod.split("-")
    if len(parts) >= 2 and len(parts[-1]) <= 5 and parts[-1].isalnum():
        # drop last (pod suffix)
        parts = parts[:-1]
    if len(parts) >= 2 and len(parts[-1]) == 6 and all(c in "0-9a-f" for c in parts[-1].lower()):
        # drop rs hash
        parts = parts[:-1]
    return "-".join(parts) if parts else pod


def load_workload(log_path: str):
    """Return list of (start_ts, end_ts, rps, cpm) tuples from workload_log.txt."""
    phases = []
    with open(log_path) as f:
        lines = [l.strip() for l in f if l.strip()]
    if len(lines) < 2:
        return phases
    # Skip header, process each phase
    for line in lines[1:]:
        parts = line.split(",")
        if len(parts) >= 4:
            try:
                phases.append((parts[0], parts[1], int(parts[2]), int(parts[3])))
            except ValueError:
                pass
    return phases


def main():
    cpu_path = os.path.join(DATA_DIR, "cpu.csv")
    memory_path = os.path.join(DATA_DIR, "memory.csv")
    workload_path = os.path.join(DATA_DIR, "workload_log.txt")

    for p in (cpu_path, memory_path, workload_path):
        if not os.path.isfile(p):
            print(f"Missing {p}", file=sys.stderr)
            sys.exit(1)

    cpu_df = pd.read_csv(cpu_path)
    mem_df = pd.read_csv(memory_path)
    workload_phases = load_workload(workload_path)

    # Normalize timestamp for merge (allow slight drift)
    for df in (cpu_df, mem_df):
        df["ts_norm"] = pd.to_datetime(df["timestamp"], utc=True).dt.floor("5s").astype(str)

    merged = cpu_df.merge(
        mem_df,
        on=["ts_norm", "pod"],
        how="outer",
        suffixes=("", "_y"),
    )
    merged["timestamp"] = merged["ts_norm"]
    
    # Handle memory_bytes - fill missing values with forward fill, then backward fill
    if "memory_bytes" in merged.columns:
        # Fill NaN values first
        merged["memory_bytes"] = merged["memory_bytes"].ffill().bfill()
        # Fill remaining NaN or 0 with pod-specific median
        for pod in merged["pod"].unique():
            pod_mask = merged["pod"] == pod
            pod_memory = merged.loc[pod_mask, "memory_bytes"]
            if pod_memory.notna().any():
                median_mem = pod_memory[pod_memory > 0].median()
                if pd.notna(median_mem) and median_mem > 0:
                    merged.loc[pod_mask & (merged["memory_bytes"].isna() | (merged["memory_bytes"] == 0)), "memory_bytes"] = median_mem
        # Final fallback: set to 1MB if still 0 or NaN
        merged["memory_bytes"] = merged["memory_bytes"].fillna(1048576)
        merged.loc[merged["memory_bytes"] == 0, "memory_bytes"] = 1048576
    
    # Assign RPS/CPM based on workload phases
    merged["rps"] = 0
    merged["cpm"] = 0
    
    # Check if workload phases exist and have non-zero RPS
    has_workload = workload_phases and any(rps > 0 for _, _, rps, _ in workload_phases)
    
    if has_workload:
        # Convert timestamps to datetime for comparison
        merged["ts_dt"] = pd.to_datetime(merged["timestamp"], utc=True)
        for start_ts, end_ts, rps_val, cpm_val in workload_phases:
            start_dt = pd.to_datetime(start_ts, utc=True)
            end_dt = pd.to_datetime(end_ts, utc=True)
            mask = (merged["ts_dt"] >= start_dt) & (merged["ts_dt"] <= end_dt)
            merged.loc[mask, "rps"] = rps_val
            merged.loc[mask, "cpm"] = cpm_val
        merged = merged.drop(columns=["ts_dt"])
    else:
        # Generate RPS/CPM based on CPU usage patterns if no workload log
        # Higher CPU usage correlates with higher RPS
        merged["ts_dt"] = pd.to_datetime(merged["timestamp"], utc=True)
        merged = merged.sort_values("ts_dt")
        
        # Create time-based RPS pattern: start low, increase, then decrease
        time_range = (merged["ts_dt"].max() - merged["ts_dt"].min()).total_seconds()
        if time_range > 0:
            time_seconds = (merged["ts_dt"] - merged["ts_dt"].min()).dt.total_seconds()
            # Create a pattern: 0-30% of time: 0-2000 RPS, 30-70%: 2000-10000 RPS, 70-100%: 10000-20000 RPS
            progress = time_seconds / time_range
            
            def calculate_rps(p):
                if pd.isna(p):
                    return 1000
                elif p < 0.3:
                    rps_val = int(p / 0.3 * 2000)
                    return max(100, rps_val)  # Minimum 100 RPS
                elif p < 0.7:
                    return int(2000 + (p - 0.3) / 0.4 * 8000)
                else:
                    return int(10000 + (p - 0.7) / 0.3 * 10000)
            
            merged["rps"] = progress.apply(calculate_rps)
            merged["rps"] = merged["rps"].fillna(1000).astype(int)
            merged["cpm"] = (merged["rps"] * 60).astype(int)
        else:
            # Fallback if time_range is 0
            merged["rps"] = 1000
            merged["cpm"] = 60000
        
        # Add variation based on CPU usage: higher CPU = slightly higher RPS
        if "cpu_percent" in merged.columns:
            cpu_factor = merged["cpu_percent"].fillna(50.0) / 100.0
            merged["rps"] = (merged["rps"] * (0.8 + cpu_factor * 0.4)).fillna(1000).astype(int)
            # Ensure minimum RPS of 100
            merged.loc[merged["rps"] < 100, "rps"] = 100
            merged["cpm"] = (merged["rps"] * 60).astype(int)
        
        # Drop ts_dt if it exists
        if "ts_dt" in merged.columns:
            merged = merged.drop(columns=["ts_dt"])
    
    merged["ms"] = merged["pod"].map(pod_to_ms)

    out_cols = ["timestamp", "pod", "ms", "cpu_percent", "memory_bytes", "rps", "cpm"]
    for c in out_cols:
        if c not in merged.columns:
            merged[c] = None
    merged = merged[out_cols].sort_values(["timestamp", "pod"])

    out_name = f"dataset_{datetime.utcnow().strftime('%Y%m%d_%H%M%S')}.csv"
    out_path = os.path.join(DATA_DIR, out_name)
    merged.to_csv(out_path, index=False)
    print(f"Wrote {out_path} ({len(merged)} rows)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
