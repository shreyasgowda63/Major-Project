#!/usr/bin/env bash
# Collect exactly 1000 rows of CPU and memory data from DeathStarBench at 5-second intervals.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${PROJECT_DIR}"

[ -f config.env ] && source config.env

DATA_DIR="${DATA_DIR:-./data}"
TARGET_ROWS=1000
mkdir -p "${DATA_DIR}"

# Clear previous run so we don't append to old data
rm -f "${DATA_DIR}/cpu.csv" "${DATA_DIR}/memory.csv" "${DATA_DIR}/workload_log.txt"

echo "Starting CPU exporter (background)..."
python3 "${SCRIPT_DIR}/cpu_exporter.py" &
CPU_PID=$!
echo "Starting memory exporter (background)..."
python3 "${SCRIPT_DIR}/memory_exporter.py" &
MEM_PID=$!

# Allow a few samples before checking
sleep $((SAMPLE_INTERVAL + 2))

echo "Collecting REAL DeathStarBench data until we reach ${TARGET_ROWS} rows..."
echo "This will take approximately $((TARGET_ROWS / 33 * SAMPLE_INTERVAL / 60)) minutes"

# Monitor CPU CSV (it should have same number of rows as memory)
while true; do
    if [ -f "${DATA_DIR}/cpu.csv" ]; then
        ROW_COUNT=$(tail -n +2 "${DATA_DIR}/cpu.csv" | wc -l)
        if [ "$ROW_COUNT" -ge "$TARGET_ROWS" ]; then
            echo "Reached ${ROW_COUNT} rows. Stopping exporters..."
            break
        fi
        # Print progress every 10 seconds
        if [ $((ROW_COUNT % 100)) -eq 0 ] || [ $ROW_COUNT -lt 50 ]; then
            echo "Progress: ${ROW_COUNT}/${TARGET_ROWS} rows collected..."
        fi
    fi
    sleep 2
done

echo "Stopping exporters..."
kill $CPU_PID $MEM_PID 2>/dev/null || true
wait $CPU_PID $MEM_PID 2>/dev/null || true

# Verify final count
FINAL_COUNT=$(tail -n +2 "${DATA_DIR}/cpu.csv" | wc -l)
echo "Collection complete. Final row count: ${FINAL_COUNT}"

echo ""
echo "To merge the data, run:"
echo "  python3 ${SCRIPT_DIR}/merge.py"
