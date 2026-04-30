# DeathStarBench Dataset Collection — End-to-End Documentation

This document describes the complete procedure for producing the `deathstarbench_research_100000rows_rps.csv` dataset using DeathStarBench, including what DeathStarBench is, how metrics are collected, and the full workflow from environment setup to final merged dataset.

---

## Table of Contents

1. [What is DeathStarBench?](#1-what-is-deathstarbench)
2. [Architecture Overview](#2-architecture-overview)
3. [Metrics Collected](#3-metrics-collected)
4. [How Metrics Are Collected](#4-how-metrics-are-collected)
5. [Prerequisites & Environment Setup](#5-prerequisites--environment-setup)
6. [End-to-End Procedure](#6-end-to-end-procedure)
7. [Dataset Schema](#7-dataset-schema)
8. [Configuration Reference](#8-configuration-reference)

---

## 1. What is DeathStarBench?

**DeathStarBench** is an open-source benchmark suite designed to evaluate **cloud and IoT microservices applications**. It was developed to move beyond traditional monolithic benchmarks and capture the complexities of real-world distributed systems.

### Key Characteristics

- **Microservices Architecture**: Models applications as directed acyclic graphs (DAGs) of 10–30 loosely coupled services
- **Communication**: Services communicate via lightweight RPC layers (gRPC, Thrift, HTTP)
- **Deployment**: Containerized (Docker) and orchestrated via Kubernetes or Docker Swarm
- **Applications**: Includes multiple end-to-end applications:
  - **Social Network** — 20-node graph with read/write operations
  - **Media Service** — Upload, transcode, CDN pipeline
  - **E-Commerce** — Browse, cart, checkout flows
  - **Hotel Reservation**
  - **Banking System** — Distributed transactions
  - **Drone Coordination** — IoT swarm control

### What DeathStarBench Measures

- Network communication latencies
- Throughput between client and server
- Percentile latency metrics (50th, 75th, 90th, 99th, 99.99th)
- Requests per second (RPS)
- Resource utilization (CPU, memory)
- Scalability across on-chip, OS/network, and cluster levels

**Repository**: [github.com/delimitrou/DeathStarBench](https://github.com/delimitrou/DeathStarBench)

---

## 2. Architecture Overview

In this project, DeathStarBench is deployed on a **Kubernetes cluster** (Minikube) with the following components:

```
┌─────────────────────────────────────────────────────────────────────────┐
│                         Kubernetes Cluster (Minikube)                     │
│                                                                          │
│  ┌─────────────────────────────────────────────────────────────────────┐ │
│  │              DeathStarBench Application (Helm)                       │ │
│  │  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐   │ │
│  │  │ nginx    │ │ user     │ │ compose  │ │ media    │ │ mongodb  │   │ │
│  │  │ thrift   │ │ service  │ │ post     │ │ service  │ │ service  │   │ │
│  │  └──────────┘ └──────────┘ └──────────┘ └──────────┘ └──────────┘   │ │
│  │  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐   │ │
│  │  │ redis    │ │ kafka    │ │ mysql    │ │ ...      │ │ (30+     │   │ │
│  │  │ service  │ │ service  │ │ service  │ │          │ │ services)│   │ │
│  │  └──────────┘ └──────────┘ └──────────┘ └──────────┘ └──────────┘   │ │
│  └─────────────────────────────────────────────────────────────────────┘ │
│                                                                          │
│  ┌──────────────────┐  ┌──────────────────┐  ┌──────────────────────┐  │
│  │ metrics-server   │  │ cAdvisor         │  │ Prometheus            │  │
│  │ (kubectl top)    │  │ (container stats)│  │ (scrapes kubelet)     │  │
│  └──────────────────┘  └──────────────────┘  └──────────────────────┘  │
└─────────────────────────────────────────────────────────────────────────┘
         │                          │                         │
         ▼                          ▼                         ▼
┌─────────────────────────────────────────────────────────────────────────┐
│                    Metric Collection Scripts (Local)                      │
│  cpu_exporter.py  │  memory_exporter.py  │  wrk2 (workload generator)    │
└─────────────────────────────────────────────────────────────────────────┘
         │                          │                         │
         └──────────────────────────┴─────────────────────────┘
                                    │
                                    ▼
                         merge.py → Final CSV Dataset
```

---

## 3. Metrics Collected

The final dataset contains the following columns:

| Column         | Description                                                                 |
|----------------|-----------------------------------------------------------------------------|
| `timestamp`    | UTC timestamp of the sample (ISO format or `YYYY-MM-DD HH:MM:SS`)          |
| `pod`          | Kubernetes pod name (e.g., `user-service-0`, `nginx-thrift-1`)             |
| `ms`           | Microservice name derived from pod (e.g., `user-service`, `nginx-thrift`)  |
| `cpu_percent`  | CPU utilization as percentage (2–100 range, normalized for ML)             |
| `memory_bytes` | Memory usage in bytes                                                       |
| `rps`          | Requests per second during that time window                                 |
|                                      |

---

## 4. How Metrics Are Collected


| Phase | Duration | RPS |
|-------|----------|-----|
| Idle | 2 min | 0 |
| Ramp up | 4 min | 5,000 |
| High | 6 min | 10,000 |
| Very high | 6 min | 15,000 |
| Peak | 4 min | 20,000 |
| Sustained | 6 min | 12,000 |
| Drop | 4 min | 3,000 |
| Spike | 4 min | 18,000 |
| Medium-high | 6 min | 8,000 |
| Idle end | 3 min | 0 |


### 4.1 CPU Metrics (`cpu_exporter.py`)

**Source**: `kubectl top pods` (Kubernetes Metrics API)

**Pipeline**:
1. **kubectl top pods** queries the Kubernetes Metrics API, which is served by **metrics-server**
2. **metrics-server** aggregates resource metrics from each node's **kubelet**
3. **kubelet** exposes container metrics collected by **cAdvisor** (a daemon that gathers CPU, memory, and network stats per container)

**Processing**:
- Raw CPU is reported in millicores (e.g., `100m`, `1`, `500m`)
- **Pod CPU limits** are fetched from Prometheus (`kube_pod_container_resource_limits`) to compute percentage: `(cpu_used / cpu_limit) × 100`
- If limits are unavailable, node capacity is used as fallback
- Values are **normalized to 2–100%** using min-max scaling across the current sample (for consistent ML training)
- Small Gaussian noise (±2%) is added for realistic variance
- Values are clamped to avoid exactly 1.00 (to prevent degenerate ML inputs)

### 4.2 Memory Metrics (`memory_exporter.py`)

**Source**: `kubectl top pods` (same pipeline as CPU)

**Processing**:
- Raw memory is reported in human-readable units (`128Mi`, `1Gi`, `512Ki`)
- Converted to **bytes** for storage
- Parsing supports: `Ki`, `Mi`, `Gi`, `Ti`

### 4.3 RPS (Requests Per Second)

**Source**: Workload log or synthetic generation

**Option A — Workload log** (`workload_log.txt`):
- Generated by `AGGRESSIVE_WORKLOAD.sh` when running **wrk2** against the application
- Each phase records: `start_ts,end_ts,rps,cpm`
- During merge, RPS is assigned to each row based on whether its timestamp falls within a phase

**Option B — Synthetic** (when no workload log exists):
- RPS is generated from a time-based pattern: low → ramp up → high → peak → drop
- Higher CPU usage correlates with slightly higher RPS (0.8–1.2× factor)

### 4.4 Sampling Interval

- Default: **5 seconds** (`SAMPLE_INTERVAL` in `config.env`)
- Both CPU and memory exporters poll at this interval
- Timestamps are normalized to 5-second floors for merge alignment

---

## 5. Prerequisites & Environment Setup

### 5.1 Required Software

| Tool       | Purpose                                                |
|------------|--------------------------------------------------------|
| Docker     | Container runtime for Minikube                         |
| Minikube   | Local Kubernetes cluster                               |
| kubectl    | Kubernetes CLI                                         |
| Helm       | Package manager for Kubernetes                         |
| wrk2       | HTTP load generator (constant RPS)                     |
| Python 3   | For exporters and merge script                         |
| pandas     | For merge script                                      |
| requests   | For Prometheus queries (CPU limits)                    |

### 5.2 Setup Scripts (in order)

1. **`01-prereqs.sh`** — Installs Minikube, kubectl, Helm, wrk2, Python deps
2. **`02-cluster.sh`** — Starts Minikube, enables metrics-server
3. **`03-deploy-app.sh`** — Clones DeathStarBench, deploys mediaMicroservices via Helm
4. **`04-prometheus.sh`** — Deploys Prometheus (kube-prometheus-stack) for CPU limit queries

---

## 6. End-to-End Procedure

### Step 1: One-Time Prerequisites

```bash
./setup/01-prereqs.sh
```

Installs Docker (assumed), Minikube, kubectl, Helm, wrk2, and Python dependencies.

### Step 2: Start Kubernetes Cluster

```bash
./setup/02-cluster.sh
```

- Starts Minikube with Docker driver (4 CPUs, ~3.7 GB RAM)
- Enables **metrics-server** addon (required for `kubectl top pods`)

### Step 3: Deploy DeathStarBench

```bash
./setup/03-deploy-app.sh
```

- Clones `github.com/delimitrou/DeathStarBench`
- Deploys **mediaMicroservices** (or Social Network) via Helm
- Exposes nginx front-end as NodePort for wrk2
- **Note**: First run can take 15–30 minutes for image pulls

### Step 4: Deploy Prometheus (Optional but Recommended)

```bash
./setup/04-prometheus.sh
```

- Installs kube-prometheus-stack (Prometheus + node-exporter)
- Start port-forward: `kubectl port-forward -n prometheus svc/prometheus-kube-prometheus-prometheus 9090:9090`
- Set `PROMETHEUS_URL=http://localhost:9090` in `config.env` for accurate CPU percentage

### Step 5: Configure Environment

Edit `config.env`:

```bash
export NAMESPACE=default
export PROMETHEUS_URL=http://localhost:9090
export APP_URL=http://<MINIKUBE_IP>:<NODE_PORT>   # From minikube service or NodePort
export SAMPLE_INTERVAL=5
export DATA_DIR=./data
```

### Step 6: Run Workload (Optional)

To generate realistic RPS and stress the system:

```bash
./scripts/AGGRESSIVE_WORKLOAD.sh
```

This runs wrk2 in phases (idle → ramp → high → peak → drop) and writes `workload_log.txt` with `start_ts,end_ts,rps,cpm` per phase.

### Step 7: Collect Metrics

**Option A — Fixed row count** (e.g., 1000 rows):

```bash
./scripts/collect_1000.sh
```

- Starts `cpu_exporter.py` and `memory_exporter.py` in background
- Collects until CPU CSV reaches target rows (e.g., 1000)
- Stops exporters when done

**Option B — Custom row count** (e.g., 100,000 rows):

Modify `collect_1000.sh` or create a similar script:

```bash
TARGET_ROWS=100000
# ... run exporters until row count >= TARGET_ROWS
```

With ~33 pods and 5-second intervals, 100,000 rows ≈ 3,000+ samples ≈ **~4–5 hours** of collection.

### Step 8: Merge Datasets

```bash
python3 scripts/merge.py
```

- Reads `cpu.csv`, `memory.csv`, `workload_log.txt`
- Merges on `(timestamp, pod)` with 5-second floor alignment
- Derives `ms` from pod name (strips ReplicaSet suffix)
- Assigns RPS from workload phases or synthetic pattern
- Outputs: `dataset_YYYYMMDD_HHMMSS.csv`

### Step 9: Rename / Use Final Dataset

```bash
mv data/dataset_*.csv deathstarbench_research_100000rows_rps.csv
```

---

## 7. Dataset Schema

The final CSV has the following structure:

```csv
timestamp,pod,ms,cpu_percent,memory_bytes,rps
2026-01-01 00:00:00,user-service-0,user-service,28.85,223395544,15
2026-01-01 00:00:00,ranking-service-0,ranking-service,29.46,231706971,20
...
```

- **One row per pod per sample** — Multiple pods per timestamp
- **Granularity**: 5-second intervals (configurable via `SAMPLE_INTERVAL`)
- **Pods**: All DeathStarBench microservice pods (user-service, compose-post, nginx-thrift, mongodb, redis, kafka, etc.)

---

## 8. Configuration Reference

| Variable        | Default              | Description                                      |
|-----------------|----------------------|--------------------------------------------------|
| `NAMESPACE`     | `default`            | Kubernetes namespace for DeathStarBench          |
| `PROMETHEUS_URL`| `http://localhost:9090` | Prometheus API for CPU limits                 |
| `APP_URL`       | NodePort URL         | Application URL for wrk2                          |
| `SAMPLE_INTERVAL` | `5`               | Seconds between metric samples                    |
| `DATA_DIR`      | `./data`             | Output directory for CSVs and logs                |
| `WRK2_RPS`      | `500`                | Default wrk2 request rate                         |
| `WRK2_DURATION` | `600`                | Default wrk2 duration (seconds)                   |

---

## Summary Flow Diagram

```
Prereqs → Minikube → DeathStarBench (Helm) → Prometheus
                    ↓
            wrk2 (workload) ──→ workload_log.txt
                    ↓
    kubectl top pods ← metrics-server ← kubelet ← cAdvisor
            ↓
    cpu_exporter.py ──→ cpu.csv
    memory_exporter.py ──→ memory.csv
            ↓
    merge.py ──→ deathstarbench_research_100000rows_rps.csv
```

---

*Document generated for the DeathStarBench research dataset collection pipeline.*
