import csv
import numpy as np
import random
from datetime import datetime, timedelta

np.random.seed(42)
random.seed(42)

TARGET_ROWS = 7_000_000
SECONDS = 86400
START = datetime(2026,1,1)

microservices = [
"nginx-thrift","compose-post-service","post-storage-service","user-service",
"user-timeline-service","home-timeline-service","social-graph-service",
"media-service","url-shorten-service","text-service","unique-id-service",
"notification-service","recommendation-service","search-service",
"analytics-service","metrics-service","auth-service","session-service",
"profile-service","friend-service","message-service","cache-service",
"redis-service","mongodb-service","mysql-service","kafka-service",
"gateway-service","image-processing-service","video-processing-service",
"ranking-service","ads-service","billing-service"
]

base_load = {ms: np.random.randint(30,90) for ms in microservices}
pods = {ms:2 for ms in microservices}

def regime(t):

    if t < 21600:      # night
        return 0.5
    elif t < 43200:    # morning ramp
        return 0.7 + (t-21600)/21600
    elif t < 64800:    # peak
        return 2.0
    else:              # evening decay
        return 1.2

path="deathstarbench_1day_dataset.csv"

rows=0
sec=0

with open(path,"w",newline="") as f:

    writer=csv.writer(f)
    writer.writerow(["timestamp","pod","ms","cpu_percent","memory_bytes","rps"])

    while rows < TARGET_ROWS:

        timestamp = START + timedelta(seconds=sec % SECONDS)
        t = sec % SECONDS

        multiplier = regime(t)

        # hourly seasonality
        seasonal = 1 + 0.25*np.sin(2*np.pi*t/3600)

        # sparse microservice activity
        active = max(4,min(np.random.poisson(10),20))
        services = random.sample(microservices,active)

        for ms in services:

            lam = base_load[ms] * multiplier * seasonal

            rps_total = np.random.poisson(max(lam,1))

            # outliers
            if np.random.rand() < 0.005:
                rps_total *= np.random.randint(3,10)

            # autoscaling behaviour
            if rps_total > base_load[ms]*2:
                pods[ms] = min(pods[ms]+1,8)

            elif rps_total < base_load[ms]*0.5:
                pods[ms] = max(pods[ms]-1,1)

            replicas = pods[ms]

            for r in range(replicas):

                if rows >= TARGET_ROWS:
                    break

                pod_rps = np.random.poisson(rps_total/replicas)

                cpu = max(
                    0,
                    min(
                        100,
                        (pod_rps/(base_load[ms]*1.3))*100 + np.random.normal(0,8)
                    )
                )

                memory = int(
                    200_000_000
                    + pod_rps * 1_500_000
                    + abs(np.random.normal(0,5_000_000))
                )

                writer.writerow([
                    timestamp,
                    f"{ms}-{r}",
                    ms,
                    round(cpu,2),
                    memory,
                    int(pod_rps)
                ])

                rows += 1

        sec += 1

print("Dataset generated:", rows, "rows")