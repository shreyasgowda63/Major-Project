# wrk2 HTTP Benchmarker — Workload Generator

This document describes the wrk2-based workload generator used in the DeathStarBench dataset collection pipeline.

---

## What is wrk2?

**wrk2** is an HTTP benchmarking tool (a fork of wrk) that maintains a **constant request rate** (RPS). Unlike original wrk, which scales load by connections, wrk2 uses the `-R` flag to target a fixed requests-per-second rate, making it ideal for reproducible load testing.

- **Repository**: [github.com/kinvolk/wrk2](https://github.com/kinvolk/wrk2)
- **Installation**: Built from source in `setup/01-prereqs.sh`, installed to `~/.local/wrk2`

---

## Target Endpoint

The workload targets:

```
http://<APP_URL>/wrk2-api/review/compose
```

- **mediaMicroservices**: compose-review (movie review composition)
- **Social Network**: similar compose/post-style API

This endpoint triggers a chain of microservices (nginx → compose-post → user → media → etc.), distributing load across the system.

---

## wrk2 Command Parameters

```bash
wrk2 -t<threads> -c<connections> -d<duration>s -R<rps> -L <URL>
```

| Flag | Meaning | Example |
|------|---------|---------|
| `-t` | Number of threads | `-t4` |
| `-c` | Number of connections | `-c100` |
| `-d` | Duration | `-d60s` |
| `-R` | Target RPS (constant rate) | `-R5000` |
| `-L` | Print latency stats | `-L` |

---

## Phased Workload (AGGRESSIVE_WORKLOAD.sh)

The script runs multiple phases to create varying load and CPU usage:

| Phase | Duration | RPS | Purpose |
|-------|----------|-----|---------|
| Idle | 2 min | 0 | Baseline |
| Ramp up | 4 min | 5,000 | Gradual increase |
| High | 6 min | 10,000 | Sustained load |
| Very high | 6 min | 15,000 | Higher load |
| Peak | 4 min | 20,000 | Maximum load |
| Sustained | 6 min | 12,000 | Steady high load |
| Drop | 4 min | 3,000 | Sudden decrease |
| Spike | 4 min | 18,000 | Short burst |
| Medium-high | 6 min | 8,000 | Moderate load |
| Idle end | 3 min | 0 | Return to baseline |

**Total duration: 45 minutes**

**Threads and connections** scale with RPS:

- `threads = RPS/500 + 4` (min 4, max 32)
- `connections = RPS/10` (min 100)

---


`merge.py` uses these time ranges to assign RPS to each row in the merged dataset.

## Flow Summary

```
AGGRESSIVE_WORKLOAD.sh
        │
        ├── Resolve APP_URL (NodePort or minikube service)
        ├── For each phase:
        │       ├── If RPS=0: sleep (idle)
        │       └── Else: wrk2 -t... -c... -d...s -R<rps> -L <URL>
        │
        └── Append start_ts,end_ts,rps,cpm → workload_log.txt
                    │
                    ▼
            merge.py uses workload_log.txt to assign RPS to each (timestamp, pod) row
```

---

## Usage

```bash
# Source config and run workload
./scripts/AGGRESSIVE_WORKLOAD.sh
```

Ensure `config.env` has `APP_URL` set (NodePort or minikube service URL).
