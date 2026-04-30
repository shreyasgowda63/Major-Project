# Quick Start - Dataset Collection

## ✅ Current Status: READY

- **All pods**: 33/33 Running ✅
- **nginx**: Running and responding (HTTP 200) ✅
- **Service URL**: `http://127.0.0.1:40085` ✅
- **config.env**: Updated with nginx URL ✅

## ⚠️ Important: Service URL on Linux Docker Driver

The `minikube service` command creates a tunnel that **needs the terminal to stay open**. If you close that terminal, the URL will stop working.

**Two options:**

### Option 1: Keep tunnel open (current)
- Keep the terminal where you ran `minikube service` open
- Use `http://127.0.0.1:40085` (already in config.env)

### Option 2: Use kubectl port-forward (more reliable)
```bash
# In a separate terminal (keep it open):
kubectl port-forward -n default svc/nginx-web-server-nodeport 8080:8080

# Then update config.env:
export APP_URL=http://localhost:8080
```

## 🚀 Next Steps

### 1. Install Prometheus (for memory metrics)
```bash
./setup/04-prometheus.sh

# In a separate terminal (keep it open):
kubectl port-forward -n prometheus svc/prometheus-kube-prometheus-prometheus 9090:9090
```

### 2. Run Dataset Collection
```bash
source config.env
./scripts/collect_all.sh
```

This will:
- Start CPU exporter (kubectl top every 5s)
- Start memory exporter (Prometheus every 5s)
- Run wrk2 workload for 10 minutes (500 RPS)
- Merge all data into `data/dataset_<timestamp>.csv`

### 3. Check Output
```bash
ls -lh data/dataset_*.csv
head data/dataset_*.csv
```

## 📊 Expected Output CSV Columns

- `timestamp` - ISO8601 timestamp (5s resolution)
- `pod` - Kubernetes pod name
- `ms` - Microservice name (derived from pod)
- `cpu_millicores` - CPU usage in millicores
- `cpu_percent` - CPU usage percentage (0-100)
- `memory_bytes` - Memory working set in bytes
- `rps` - Request rate (requests/second)
- `cpm` - Requests per minute

## 🔧 Troubleshooting

**If service URL stops working:**
```bash
# Re-run minikube service (keep terminal open):
minikube service nginx-web-server-nodeport -n default --url

# Or use port-forward:
kubectl port-forward -n default svc/nginx-web-server-nodeport 8080:8080
```

**If Prometheus not accessible:**
```bash
# Check if Prometheus is installed:
kubectl get pods -n prometheus

# Port-forward if needed:
kubectl port-forward -n prometheus svc/prometheus-kube-prometheus-prometheus 9090:9090
```
