# Quick Reference Guide

One-page reference for common operations and troubleshooting.

## Access URLs

| Service | URL | Credentials |
|---------|-----|-------------|
| ArgoCD | http://your-ip:30080 | admin / (from secret) |
| Airflow | http://your-ip:30081 | admin / admin |
| Grafana | http://your-ip:30030 | admin / admin |
| Prometheus | http://your-ip:30090 | - |
| Alertmanager | http://your-ip:30093 | - |

## Common Commands

### MicroK8s
```bash
# Status
microk8s status

# Enable addon
microk8s enable <addon>

# Restart
microk8s stop && microk8s start

# Reset (WARNING: deletes all data)
microk8s reset
```

### Kubectl
```bash
# Get resources
kubectl get pods -n <namespace>
kubectl get svc -n <namespace>
kubectl get all --all-namespaces

# Describe resource
kubectl describe pod -n <namespace> <pod-name>

# Logs
kubectl logs -n <namespace> <pod-name>
kubectl logs -n <namespace> <pod-name> --previous

# Execute command
kubectl exec -it -n <namespace> <pod-name> -- /bin/bash

# Port forward
kubectl port-forward -n <namespace> <pod-name> <local-port>:<pod-port>
```

### Helm
```bash
# List releases
helm list -A

# Get values
helm get values <release> -n <namespace>

# Upgrade release
helm upgrade <release> <chart> -n <namespace> -f values.yaml

# Uninstall
helm uninstall <release> -n <namespace>
```

## Troubleshooting Quick Fixes

### Pod CrashLoopBackOff
```bash
kubectl logs -n <namespace> <pod-name> --previous
kubectl describe pod -n <namespace> <pod-name>
kubectl delete pod -n <namespace> <pod-name>
```

### Service Not Accessible
```bash
kubectl get svc -n <namespace>
kubectl get endpoints -n <namespace> <service>
kubectl describe svc -n <namespace> <service>
```

### Storage Issues
```bash
kubectl get pvc -n <namespace>
kubectl describe pvc -n <namespace> <pvc-name>
ls -la /var/snap/microk8s/common/default-storage/
```

### Grafana Sidecar Failing
```bash
# Apply SSL fix
kubectl apply -f configs/grafana-sidecar-fix.yaml
kubectl delete pod -n monitoring -l app.kubernetes.io/name=grafana
```

### Airflow DAGs Not Appearing
```bash
kubectl logs -n airflow -l component=scheduler --tail=50
kubectl exec -n airflow <scheduler-pod> -- airflow dags list
kubectl rollout restart deployment -n airflow airflow-scheduler
```

### Prometheus Not Scraping
```bash
# Check targets: http://your-ip:30090/targets
kubectl get servicemonitor -n <namespace>
kubectl logs -n monitoring prometheus-prometheus-stack-kube-prom-prometheus-0
```

## Important File Locations

### On Host
```
/var/snap/microk8s/common/default-storage/  # Persistent volumes
/var/snap/microk8s/current/args/            # MicroK8s configuration
~/.kube/config                              # Kubectl configuration
```

### In Containers
```
/opt/airflow/dags/              # Airflow DAGs
/etc/prometheus/                # Prometheus config
/etc/grafana/                   # Grafana config
/etc/alertmanager/              # Alertmanager config
```

## Resource Management

### Scale Deployment
```bash
kubectl scale deployment -n <namespace> <deployment> --replicas=<count>
```

### Update Resources
```bash
kubectl set resources deployment -n <namespace> <deployment> \
  --limits=cpu=2,memory=2Gi \
  --requests=cpu=500m,memory=512Mi
```

### Restart Deployment
```bash
kubectl rollout restart deployment -n <namespace> <deployment>
```

## Backup Commands

### Export All Resources
```bash
kubectl get all --all-namespaces -o yaml > cluster-backup.yaml
```

### Backup Persistent Data
```bash
sudo tar -czf pv-backup.tar.gz /var/snap/microk8s/common/default-storage/
```

### Backup Airflow Database
```bash
kubectl exec -n airflow <postgres-pod> -- pg_dump -U airflow airflow > airflow-db.sql
```

### Backup Grafana Dashboards
```bash
curl -u admin:admin http://your-ip:30030/api/search?type=dash-db | \
  jq -r '.[].uid' | \
  xargs -I {} curl -u admin:admin http://your-ip:30030/api/dashboards/uid/{} > {}.json
```

## Useful PromQL Queries

```promql
# CPU usage by pod
sum(rate(container_cpu_usage_seconds_total{namespace="airflow"}[5m])) by (pod)

# Memory usage by pod
sum(container_memory_working_set_bytes{namespace="airflow"}) by (pod)

# Airflow DAG count
airflow_dagbag_size

# Airflow task success rate
rate(airflow_ti_finish{state="success"}[5m])

# Active alerts
ALERTS{alertstate="firing"}
```

## Emergency Procedures

### Cluster Unresponsive
```bash
microk8s stop
microk8s start
microk8s status --wait-ready
```

### Prometheus Out of Space
```bash
# Reduce retention
kubectl edit prometheus -n monitoring prometheus-stack-kube-prom-prometheus
# Set retention: 7d instead of 15d

# Or expand PVC
kubectl edit pvc -n monitoring prometheus-prometheus-stack-kube-prom-prometheus-db-prometheus-prometheus-stack-kube-prom-prometheus-0
```

### Airflow Database Corruption
```bash
# Backup first
kubectl exec -n airflow <postgres-pod> -- pg_dump -U airflow airflow > backup.sql

# Reset database
kubectl exec -n airflow <scheduler-pod> -- airflow db reset -y

# Re-initialize
kubectl exec -n airflow <scheduler-pod> -- airflow db init
```

## Monitoring Health Checks

### Quick Health Check
```bash
# All pods should be Running
kubectl get pods --all-namespaces | grep -v Running

# Check node status
kubectl get nodes

# Check PVC status
kubectl get pvc --all-namespaces | grep -v Bound

# Check services
kubectl get svc --all-namespaces
```

### Detailed Health Check
```bash
# Resource usage
kubectl top nodes
kubectl top pods --all-namespaces

# Recent events
kubectl get events --all-namespaces --sort-by='.lastTimestamp' | tail -20

# Component status
kubectl get componentstatuses
```

## Configuration Updates

### Update Alertmanager Config
```bash
kubectl edit secret -n monitoring alertmanager-prometheus-stack-kube-prom-alertmanager
# Make changes, save
kubectl delete pod -n monitoring alertmanager-prometheus-stack-kube-prom-alertmanager-0
```

### Update Grafana Password
```bash
kubectl exec -n monitoring <grafana-pod> -- grafana-cli admin reset-admin-password <new-password>
```

### Update Airflow Admin Password
```bash
kubectl exec -n airflow <webserver-pod> -- airflow users create \
  --username admin \
  --password <new-password> \
  --firstname Admin \
  --lastname User \
  --role Admin \
  --email admin@example.com
```

## Documentation Links

- Full Documentation: [README.md](../README.md)
- Architecture: [docs/01-architecture.md](01-architecture.md)
- Installation Guide: [docs/03-complete-installation-guide.md](03-complete-installation-guide.md)
- Troubleshooting: [docs/11-troubleshooting.md](11-troubleshooting.md)
- Monitoring: [docs/10-monitoring-dashboards.md](10-monitoring-dashboards.md)

---

**Keep this handy for daily operations!**
