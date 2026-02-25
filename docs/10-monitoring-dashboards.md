# Monitoring & Dashboards

Complete guide for dashboards and monitoring visualization.

## Grafana Dashboards

### 1. Airflow DAG Metrics Dashboard

Dashboard showing comprehensive Airflow metrics from StatsD exporter.

**Features**:
- Total DAGs count
- Success/Failed runs and tasks
- Executor metrics (slots, queued, running)
- Task duration and rates
- CPU/Memory usage per pod
- Import errors

**Import Method 1: Via ConfigMap**

Create dashboard as ConfigMap:

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: ConfigMap
metadata:
  name: airflow-dag-metrics-dashboard
  namespace: monitoring
  labels:
    grafana_dashboard: "1"
data:
  airflow-dag-metrics.json: |
    {
      "dashboard": {
        "title": "Airflow DAG Metrics & Performance",
        "uid": "airflow-dag-metrics",
        "tags": ["airflow", "dags", "metrics"],
        "timezone": "browser",
        "refresh": "30s",
        "panels": [
          {
            "id": 1,
            "title": "Total DAGs",
            "type": "stat",
            "targets": [{
              "expr": "airflow_dagbag_size"
            }],
            "gridPos": {"h": 4, "w": 3, "x": 0, "y": 0}
          },
          {
            "id": 2,
            "title": "Successful Runs (1h)",
            "type": "stat",
            "targets": [{
              "expr": "increase(airflow_dagrun_duration_success_count[1h])"
            }],
            "gridPos": {"h": 4, "w": 3, "x": 3, "y": 0}
          }
        ]
      },
      "overwrite": true
    }
EOF
```

**Import Method 2: Via Grafana UI**

1. Log into Grafana (http://your-ip:30030)
2. Dashboards → Import
3. Paste dashboard JSON
4. Select Prometheus datasource
5. Click Import

### 2. Kubernetes Cluster Dashboard

Import popular Kubernetes dashboard:

```bash
# Via Grafana UI:
# Dashboards → Import → Enter ID: 315
# Dashboard: "Kubernetes cluster monitoring (via Prometheus)"
```

Or create ConfigMap:

```bash
# Download dashboard JSON
curl -o /tmp/k8s-dashboard.json \
  https://grafana.com/api/dashboards/315/revisions/latest/download

# Create ConfigMap
kubectl create configmap -n monitoring kubernetes-cluster-dashboard \
  --from-file=kubernetes-cluster.json=/tmp/k8s-dashboard.json \
  --dry-run=client -o yaml | \
  kubectl label -f - grafana_dashboard=1 --local -o yaml | \
  kubectl apply -f -
```

### 3. Node Exporter Dashboard

System metrics dashboard:

**Dashboard ID**: 1860

1. Dashboards → Import → 1860
2. Select Prometheus datasource
3. Click Import

### 4. Custom Dashboards

Create custom dashboards via Grafana UI or JSON.

**Example: Simple CPU/Memory Dashboard**

```json
{
  "dashboard": {
    "title": "Resource Monitoring",
    "panels": [
      {
        "title": "CPU Usage by Pod",
        "targets": [{
          "expr": "sum(rate(container_cpu_usage_seconds_total{namespace=\"airflow\"}[5m])) by (pod)"
        }]
      },
      {
        "title": "Memory Usage by Pod",
        "targets": [{
          "expr": "sum(container_memory_working_set_bytes{namespace=\"airflow\"}) by (pod)"
        }]
      }
    ]
  }
}
```

## PromQL Queries

### Airflow Metrics

```promql
# DAG counts
airflow_dagbag_size

# Task success rate
rate(airflow_ti_finish{state="success"}[5m])

# Task failure rate
rate(airflow_ti_finish{state="failed"}[5m])

# Executor open slots
airflow_executor_open_slots

# Running tasks
airflow_executor_running_tasks

# DAG run duration
rate(airflow_dagrun_duration_success_sum[5m]) / rate(airflow_dagrun_duration_success_count[5m])
```

### Kubernetes Metrics

```promql
# Pod CPU usage
sum(rate(container_cpu_usage_seconds_total{namespace="airflow"}[5m])) by (pod)

# Pod memory usage
sum(container_memory_working_set_bytes{namespace="airflow"}) by (pod)

# Pod restart count
kube_pod_container_status_restarts_total{namespace="airflow"}

# Pod status
kube_pod_status_phase{namespace="airflow"}
```

### System Metrics

```promql
# Node CPU usage
100 - (avg(rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# Node memory usage
(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100

# Disk usage
(node_filesystem_size_bytes - node_filesystem_avail_bytes) / node_filesystem_size_bytes * 100
```

## Alert Visualization

### View Alerts in Grafana

1. **Alerting Tab** (Grafana-native alerts)
   - URL: http://your-ip:30030/alerting
   - Shows Grafana-managed alerts

2. **Explore Tab** (Prometheus alerts)
   - URL: http://your-ip:30030/explore
   - Query: `ALERTS{alertstate="firing"}`
   - Shows all Prometheus alerts

3. **Prometheus UI**
   - URL: http://your-ip:30090/alerts
   - Direct view of all alert rules and states

4. **Alertmanager UI**
   - URL: http://your-ip:30093/#/alerts
   - View active, silenced, and inhibited alerts

### Alert Dashboard Panel

Add alert panel to dashboard:

```json
{
  "title": "Active Alerts",
  "type": "table",
  "targets": [{
    "expr": "ALERTS{alertstate=\"firing\"}",
    "format": "table",
    "instant": true
  }],
  "transformations": [{
    "id": "organize",
    "options": {
      "excludeByName": {},
      "indexByName": {},
      "renameByName": {
        "alertname": "Alert",
        "severity": "Severity",
        "namespace": "Namespace"
      }
    }
  }]
}
```

## Troubleshooting Dashboards

### Dashboard Not Showing Data

1. **Check datasource connection**
   ```bash
   # Test Prometheus datasource
   curl -u admin:admin http://your-ip:30030/api/datasources/proxy/1/api/v1/query?query=up
   ```

2. **Verify metrics exist**
   ```bash
   # Check in Prometheus
   curl http://your-ip:30090/api/v1/query?query=airflow_dagbag_size
   ```

3. **Check time range**
   - Ensure dashboard time range includes data
   - Try "Last 1 hour" or "Last 6 hours"

4. **Verify ServiceMonitor**
   ```bash
   kubectl get servicemonitor -n airflow
   kubectl get servicemonitor -n airflow airflow-metrics -o yaml
   ```

### Sidecar Not Loading Dashboards

1. **Check sidecar logs**
   ```bash
   kubectl logs -n monitoring prometheus-stack-grafana-XXXXX -c grafana-sc-dashboard
   ```

2. **Verify ConfigMap label**
   ```bash
   kubectl get cm -n monitoring --show-labels | grep grafana_dashboard
   ```

3. **Check sidecar configuration**
   ```bash
   kubectl get deployment -n monitoring prometheus-stack-grafana -o yaml | grep -A 10 sidecar
   ```

### Metrics Missing

1. **Check Prometheus targets**
   - URL: http://your-ip:30090/targets
   - Ensure airflow-statsd target is UP

2. **Verify ServiceMonitor**
   ```bash
   kubectl describe servicemonitor -n airflow airflow-metrics
   ```

3. **Check Prometheus logs**
   ```bash
   kubectl logs -n monitoring prometheus-prometheus-stack-kube-prom-prometheus-0
   ```

## Dashboard Best Practices

### Performance Optimization

1. **Limit time range queries**
   - Use relative time ranges (Last 1h, Last 24h)
   - Avoid very large time ranges

2. **Use recording rules**
   - Pre-calculate expensive queries
   - Store as new metrics

3. **Adjust scrape intervals**
   - Balance between freshness and load
   - 30s is good default

4. **Use dashboard variables**
   - Filter by namespace, pod, etc.
   - Reduces query load

### Organization

1. **Use folders**
   - Group related dashboards
   - Example: Airflow, Kubernetes, System

2. **Add tags**
   - Easier to search and filter
   - Example: monitoring, production, airflow

3. **Set home dashboard**
   - Grafana Settings → Preferences
   - Set default dashboard

4. **Create playlists**
   - Auto-rotate through dashboards
   - Good for wall displays

## Export/Import Dashboards

### Export Dashboard

```bash
# Via Grafana API
curl -u admin:admin http://your-ip:30030/api/dashboards/uid/airflow-dag-metrics | \
  jq '.dashboard' > airflow-dashboard.json

# Or via UI: Dashboard Settings → JSON Model → Copy
```

### Import Dashboard

```bash
# Via API
curl -X POST -H "Content-Type: application/json" \
  -u admin:admin \
  -d @airflow-dashboard.json \
  http://your-ip:30030/api/dashboards/db

# Or via UI: Dashboards → Import → Upload JSON file
```

### Backup All Dashboards

```bash
# Get all dashboard UIDs
DASHBOARDS=$(curl -u admin:admin http://your-ip:30030/api/search?type=dash-db | jq -r '.[].uid')

# Export each dashboard
mkdir -p ~/grafana-dashboards
for uid in $DASHBOARDS; do
  curl -u admin:admin http://your-ip:30030/api/dashboards/uid/$uid | \
    jq '.dashboard' > ~/grafana-dashboards/$uid.json
done
```

---

**Previous**: [Complete Installation Guide](03-complete-installation-guide.md)  
**Next**: [Troubleshooting Guide](11-troubleshooting.md)
