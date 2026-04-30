###############################################################################
# Poisson-based workload generator (ADDED; existing logic kept below)
###############################################################################

# This block provides a Poisson-style workload using curl. It treats the
# configured RPS as an average rate and generates exponentially distributed
# inter-arrival times between individual requests.

POISSON_APP_URL="${APP_URL:-http://localhost:8080}"
POISSON_URL="${POISSON_APP_URL}/wrk2-api/review/compose"

# Format: "<duration_seconds> <avg_rps> <description>"
POISSON_PHASES=(
  "120 0 'Idle (Poisson)'"
  "240 5000 'Ramp up (Poisson)'"
  "360 10000 'High (Poisson)'"
  "360 15000 'Very high (Poisson)'"
  "240 20000 'Peak (Poisson)'"
)

run_poisson_phase() {
  local duration="$1"
  local rps="$2"
  local desc="$3"

  if [[ "$rps" -le 0 ]]; then
    echo "[$(date +%H:%M:%S)] ${desc} - Sleeping for ${duration}s (idle Poisson)..."
    sleep "$duration"
    return
  fi

  echo "[$(date +%H:%M:%S)] ${desc} - Poisson arrivals with mean RPS=${rps}"

  local lambda="$rps"
  local end_time=$((SECONDS + duration))

  while (( SECONDS < end_time )); do
    # Generate a uniform(0,1) random number using awk
    local u
    u="$(awk -v seed="$RANDOM" 'BEGIN{srand(seed); print rand()}')"

    # Exponential inter-arrival time with mean 1/lambda: -ln(u)/lambda
    local sleep_seconds
    sleep_seconds="$(awk -v l="$lambda" -v u="$u" 'BEGIN{print -log(u)/l}')"

    # If sleep_seconds is empty or invalid, break to avoid tight loop
    if [[ -z "$sleep_seconds" ]]; then
      break
    fi

    # Sleep for that random time, then send ONE request
    sleep "$sleep_seconds"
    curl -s "${POISSON_URL}" >/dev/null 2>&1 &
  done

  wait || true
}

run_poisson_workload() {
  for phase in "${POISSON_PHASES[@]}"; do
    # shellcheck disable=SC2086
    read -r duration rps desc <<< "$phase"
    run_poisson_phase "$duration" "$rps" "$desc"
  done
}

# # Uncomment the following line to actually run the Poisson-based workload:
# # run_poisson_workload

# # #!/usr/bin/env bash
# # # ULTRA-AGGRESSIVE workload to push CPU to 0-100%
# # # For project submission - generates high CPU variance

# # set -e

# # SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# # PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
# # cd "${PROJECT_DIR}"

# # [ -f config.env ] && source config.env

# # APP_URL="${APP_URL:-http://localhost:8080}"
# # DATA_DIR="${DATA_DIR:-./data}"
# # NAMESPACE="${NAMESPACE:-default}"

# # mkdir -p "${DATA_DIR}"

# # # Get service URL - use NodePort directly
# # NODE_PORT=$(kubectl get svc nginx-web-server-nodeport -n "${NAMESPACE}" -o jsonpath='{.spec.ports[0].nodePort}' 2>/dev/null)
# # if [[ -n "$NODE_PORT" ]]; then
# #   MINIKUBE_IP=$(minikube ip 2>/dev/null || echo "127.0.0.1")
# #   APP_URL="http://${MINIKUBE_IP}:${NODE_PORT}"
# #   echo "Using NodePort: ${APP_URL}"
# # else
# #   # Fallback to minikube service
# #   APP_URL="$(minikube service nginx-web-server-nodeport -n "${NAMESPACE}" --url 2>/dev/null | head -1)" || APP_URL="http://127.0.0.1:40085"
# # fi

# # WRK_BIN=""
# # for c in wrk2 wrk; do
# #   if command -v "$c" &>/dev/null; then
# #     WRK_BIN="$c"
# #     break
# #   fi
# # done

# # WRK_URL="${APP_URL}/wrk2-api/review/compose"

# # log_file="${DATA_DIR}/workload_log.txt"
# # echo "start_ts,end_ts,rps,cpm" > "${log_file}"

# # echo "=== ULTRA-AGGRESSIVE Workload for High CPU (0-100%) ==="
# # echo "URL: ${WRK_URL}"
# # echo "Watch CPU: kubectl top pods -n ${NAMESPACE} -w"
# # echo ""

# # AGGRESSIVE PHASES - 45 minutes total, high RPS for CPU variance
# PHASES=(
#   "120 0 'Idle'"
#   "240 5000 'Ramp up'"
#   "360 10000 'High'"
#   "360 15000 'Very high'"
#   "240 20000 'Peak'"
#   "360 12000 'Sustained'"
#   "240 3000 'Drop'"
#   "240 18000 'Spike'"
#   "360 8000 'Medium-high'"
#   "180 0 'Idle end'"
# )

# for phase in "${PHASES[@]}"; do
#   read duration rps desc <<< "$phase"
#   cpm=$((rps * 60))
  
#   # Calculate threads/connections based on RPS
#   threads=$((rps / 500 + 4))  # At least 4 threads, scale with RPS
#   connections=$((rps / 10))    # Connections scale with RPS
#   if [[ $connections -lt 100 ]]; then connections=100; fi
#   if [[ $threads -gt 32 ]]; then threads=32; fi
  
#   if [[ $rps -eq 0 ]]; then
#     echo "[$(date +%H:%M:%S)] ${desc} - Sleeping for ${duration}s..."
#     start_ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
#     slept=0
#     # Sleep in 10-second chunks so the user sees progress and
#     # it doesn't look like the script is stuck.
#     while [[ $slept -lt $duration ]]; do
#       chunk=$(( duration - slept ))
#       if [[ $chunk -gt 10 ]]; then
#         chunk=10
#       fi
#       sleep "$chunk"
#       slept=$(( slept + chunk ))
#       echo "  idle progress: ${slept}/${duration}s"
#     done
#     end_ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
#     echo "${start_ts},${end_ts},0,0" >> "${log_file}"
#   else
#     echo "[$(date +%H:%M:%S)] ${desc} - RPS=${rps}, threads=${threads}, conn=${connections}"
#     start_ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    
#     "$WRK_BIN" -t"${threads}" -c"${connections}" -d"${duration}s" -R"${rps}" -L "${WRK_URL}" >/dev/null 2>&1 || true
    
#     end_ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
#     echo "${start_ts},${end_ts},${rps},${cpm}" >> "${log_file}"
#     echo "  ✓ Done"
#   fi
# done

# echo ""
# echo "Workload complete! Check CPU in dataset."
