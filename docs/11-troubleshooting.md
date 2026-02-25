# Troubleshooting Guide

Common issues and solutions for the MicroK8s stack.

## General Kubernetes Issues

### Pod in CrashLoopBackOff

**Symptoms**: Pod repeatedly restarts

**Diagnosis**:
```bash
# Check pod status
kubectl get pods -n <namespace>

# Check pod events
kubectl describe pod -n <namespace> <pod-name>

# Check container logs
kubectl logs -n <namespace> <pod-name> --previous
kubectl logs -n <namespace> <pod-name> -c <container-name>
```

**Common Causes**:
1. Application error/crash
2. Missing configuration/secrets
3. Resource limits too low
4. Volume mount issues
5. Init container failures

**Solutions**:
- Fix application code/config
- Increase resource limits
- Check volume permissions
- Verify secrets exist

### Pod Pending

**Symptoms**: Pod stuck in Pending state

**Diagnosis**:
```bash
# Check pod events
kubectl describe pod -n <namespace> <pod-name>

# Check node resources
kubectl top nodes
kubectl describe nodes
```

**Common Causes**:
1. Insufficient node resources (CPU/memory)
2. PVC not bound
3. Node selector mismatch
4. Taints/tolerations

**Solutions**:
```bash
# Check PVC status
kubectl get pvc -n <namespace>

# Check storage class
kubectl get sc

# Delete and recreate pod if needed
kubectl delete pod -n <namespace> <pod-name>
```

### ImagePullBackOff

**Symptoms**: Cannot pull container image

**Diagnosis**:
```bash
kubectl describe pod -n <namespace> <pod-name>
```

**Common Causes**:
1. Image doesn't exist
2. Authentication required
3. Network issues
4. Registry unavailable

**Solutions**:
```bash
# Verify image exists
docker pull <image-name>

# Create image pull secret if needed
kubectl create secret docker-registry regcred \
  --docker-server=<registry> \
  --docker-username=<username> \
  --docker-password=<password> \
  --docker-email=<email>

# Add to pod spec
# imagePullSecrets:
# - name: regcred
```

## MicroK8s Specific Issues

### MicroK8s Not Starting

**Diagnosis**:
```bash
# Check status
microk8s status

# Check services
microk8s inspect

# Check system logs
journalctl -u snap.microk8s.daemon-kubelite -n 100
```

**Solutions**:
```bash
# Restart MicroK8s
microk8s stop
microk8s start

# Or fully reset (WARNING: Deletes all data)
microk8s reset

# Check snap issues
sudo snap refresh microk8s
```

### DNS Not Working

**Symptoms**: Pods cannot resolve service names

**Diagnosis**:
```bash
# Check CoreDNS pods
kubectl get pods -n kube-system -l k8s-app=kube-dns

# Test DNS from pod
kubectl run -it --rm debug --image=busybox --restart=Never -- nslookup kubernetes.default
```

**Solutions**:
```bash
# Restart CoreDNS
kubectl rollout restart deployment -n kube-system coredns

# Or disable/enable DNS addon
microk8s disable dns
microk8s enable dns
```

### Storage Issues

**Symptoms**: PVCs stuck in Pending

**Diagnosis**:
```bash
# Check PVC status
kubectl get pvc --all-namespaces

# Check PV status
kubectl get pv

# Check storage class
kubectl get sc
```

**Solutions**:
```bash
# Verify hostpath-provisioner is running
kubectl get pods -n kube-system -l k8s-app=hostpath-provisioner

# Check directory permissions
ls -la /var/snap/microk8s/common/default-storage/

# Restart storage provisioner
kubectl delete pod -n kube-system -l k8s-app=hostpath-provisioner
```

## ArgoCD Issues

### Application Out of Sync

**Diagnosis**:
```bash
# Check app status
argocd app get <app-name>

# Check app diff
argocd app diff <app-name>
```

**Solutions**:
```bash
# Sync manually
argocd app sync <app-name>

# Force sync (override)
argocd app sync <app-name> --force

# Prune resources not in Git
argocd app sync <app-name> --prune
```

### Git Repository Connection Issues

**Diagnosis**:
```bash
# Check repo status
argocd repo list

# Test repo connection
argocd repo get <repo-url>
```

**Solutions**:
```bash
# Remove and re-add repo
argocd repo rm <repo-url>
argocd repo add <repo-url> --username <user> --password <token>

# Or use SSH key
argocd repo add <repo-url> --ssh-private-key-path ~/.ssh/id_rsa
```

## Airflow Issues

### DAGs Not Appearing

**Diagnosis**:
```bash
# Check scheduler logs
kubectl logs -n airflow -l component=scheduler --tail=100

# Check DAG folder
kubectl exec -n airflow <scheduler-pod> -- ls -la /opt/airflow/dags/
```

**Solutions**:
```bash
# Restart scheduler
kubectl rollout restart deployment -n airflow airflow-scheduler

# Check DAG parsing
kubectl exec -n airflow <scheduler-pod> -- airflow dags list

# Check for Python errors
kubectl logs -n airflow -l component=scheduler | grep -i error
```

### Tasks Stuck in Queue

**Diagnosis**:
```bash
# Check scheduler is running
kubectl get pods -n airflow -l component=scheduler

# Check executor status
kubectl logs -n airflow -l component=scheduler | grep -i executor

# Check database connection
kubectl logs -n airflow -l component=scheduler | grep -i database
```

**Solutions**:
```bash
# Restart scheduler
kubectl rollout restart deployment -n airflow airflow-scheduler

# Check PostgreSQL is running
kubectl get pods -n airflow -l app=postgresql

# Clear stuck tasks (from airflow pod)
kubectl exec -n airflow <scheduler-pod> -- airflow tasks clear <dag-id>
```

### Webserver Not Accessible

**Diagnosis**:
```bash
# Check webserver pod
kubectl get pods -n airflow -l component=webserver

# Check service
kubectl get svc -n airflow airflow-webserver

# Check logs
kubectl logs -n airflow -l component=webserver
```

**Solutions**:
```bash
# Restart webserver
kubectl rollout restart deployment -n airflow airflow-webserver

# Check NodePort
kubectl get svc -n airflow airflow-webserver -o yaml | grep nodePort

# Port forward as alternative
kubectl port-forward -n airflow svc/airflow-webserver 8080:8080
```

### PostgreSQL Connection Issues

**Diagnosis**:
```bash
# Check PostgreSQL pod
kubectl get pods -n airflow -l app=postgresql

# Check PostgreSQL logs
kubectl logs -n airflow -l app=postgresql

# Test connection from scheduler
kubectl exec -n airflow <scheduler-pod> -- airflow db check
```

**Solutions**:
```bash
# Restart PostgreSQL
kubectl delete pod -n airflow -l app=postgresql

# Reset database (WARNING: Deletes all metadata)
kubectl exec -n airflow <scheduler-pod> -- airflow db reset

# Initialize database
kubectl exec -n airflow <scheduler-pod> -- airflow db init
```

## Prometheus/Grafana Issues

### Prometheus Not Scraping Targets

**Diagnosis**:
```bash
# Check targets in Prometheus UI
# http://your-ip:30090/targets

# Check ServiceMonitor
kubectl get servicemonitor --all-namespaces

# Check Prometheus logs
kubectl logs -n monitoring prometheus-prometheus-stack-kube-prom-prometheus-0
```

**Solutions**:
```bash
# Verify ServiceMonitor labels match Prometheus selector
kubectl get prometheus -n monitoring -o yaml | grep serviceMonitorSelector

# Restart Prometheus
kubectl delete pod -n monitoring prometheus-prometheus-stack-kube-prom-prometheus-0

# Check RBAC permissions
kubectl get clusterrole prometheus-stack-kube-prom-prometheus
```

### Grafana Sidecar Container Failing

**Symptoms**: Grafana pod 1/3 or 2/3 ready, sidecar in CrashLoopBackOff

**Common Error**: SSL certificate verification failed

**Solutions**:
```bash
# Add SKIP_TLS_VERIFY environment variable
kubectl patch deployment -n monitoring prometheus-stack-grafana --type='json' -p='[
  {
    "op": "add",
    "path": "/spec/template/spec/containers/1/env/-",
    "value": {"name": "SKIP_TLS_VERIFY", "value": "true"}
  },
  {
    "op": "add",
    "path": "/spec/template/spec/containers/2/env/-",
    "value": {"name": "SKIP_TLS_VERIFY", "value": "true"}
  }
]'

# Or apply the grafana-sidecar-fix.yaml from monitoring-gitops repo
```

### Grafana Dashboards Not Loading

**Diagnosis**:
```bash
# Check sidecar logs
kubectl logs -n monitoring <grafana-pod> -c grafana-sc-dashboard

# Check ConfigMap labels
kubectl get cm -n monitoring --show-labels | grep grafana_dashboard
```

**Solutions**:
```bash
# Verify ConfigMap has correct label
kubectl label cm -n monitoring <dashboard-cm> grafana_dashboard=1

# Restart Grafana
kubectl rollout restart deployment -n monitoring prometheus-stack-grafana

# Manual import via UI as fallback
```

### Alertmanager Not Sending Notifications

**Diagnosis**:
```bash
# Check Alertmanager status
curl http://your-ip:30093/api/v2/status

# Check config
kubectl get secret -n monitoring alertmanager-prometheus-stack-kube-prom-alertmanager -o yaml

# Check logs
kubectl logs -n monitoring alertmanager-prometheus-stack-kube-prom-alertmanager-0 -c alertmanager
```

**Solutions**:
```bash
# Verify webhook URL is correct
# Update Alertmanager config with correct Teams webhook

# Test webhook
curl -H "Content-Type: application/json" -d '{
  "text": "Test alert from Alertmanager"
}' YOUR_TEAMS_WEBHOOK_URL

# Reload Alertmanager
kubectl delete pod -n monitoring alertmanager-prometheus-stack-kube-prom-alertmanager-0
```

## Performance Issues

### High CPU Usage

**Diagnosis**:
```bash
# Check top pods
kubectl top pods --all-namespaces --sort-by=cpu

# Check node usage
kubectl top nodes
```

**Solutions**:
```bash
# Adjust resource limits
# Edit deployment/statefulset and increase limits

# Scale down non-critical components
kubectl scale deployment -n <namespace> <deployment> --replicas=0

# Add more nodes (for multi-node cluster)
microk8s add-node
```

### High Memory Usage

**Diagnosis**:
```bash
# Check top pods
kubectl top pods --all-namespaces --sort-by=memory

# Check for memory leaks
kubectl logs -n <namespace> <pod-name> | grep -i "out of memory\|oom"
```

**Solutions**:
```bash
# Increase memory limits
# Edit deployment and adjust resources

# Restart affected pods
kubectl delete pod -n <namespace> <pod-name>

# For Prometheus: Reduce retention or increase PV size
```

### Disk Space Issues

**Diagnosis**:
```bash
# Check disk usage on host
df -h /var/snap/microk8s/

# Check PV usage
kubectl get pvc --all-namespaces

# Find large directories
du -sh /var/snap/microk8s/common/default-storage/* | sort -hr
```

**Solutions**:
```bash
# Clean up unused resources
kubectl delete pod --field-selector status.phase=Succeeded --all-namespaces
kubectl delete pod --field-selector status.phase=Failed --all-namespaces

# Clean container images
microk8s ctr images ls
microk8s ctr images rm <image>

# Expand PV (if supported by storage class)
# Or reduce Prometheus retention
```

## Network Issues

### Services Not Accessible

**Diagnosis**:
```bash
# Check service exists
kubectl get svc -n <namespace>

# Check endpoints
kubectl get endpoints -n <namespace> <service-name>

# Test from within cluster
kubectl run -it --rm debug --image=busybox --restart=Never -- wget -O- http://<service-name>.<namespace>:port
```

**Solutions**:
```bash
# Verify pod selector matches
kubectl get svc -n <namespace> <service-name> -o yaml | grep selector
kubectl get pods -n <namespace> --show-labels

# Check pod is ready
kubectl get pods -n <namespace>

# Verify port configuration
kubectl describe svc -n <namespace> <service-name>
```

### NodePort Not Working

**Diagnosis**:
```bash
# Check NodePort assignment
kubectl get svc <service-name> -o yaml | grep nodePort

# Check firewall
sudo ufw status
sudo iptables -L -n | grep <port>
```

**Solutions**:
```bash
# Allow port in firewall
sudo ufw allow <nodeport>/tcp

# Verify service type is NodePort
kubectl patch svc <service-name> -p '{"spec":{"type":"NodePort"}}'
```

## Recovery Procedures

### Complete Cluster Reset

**WARNING**: This deletes ALL data!

```bash
# Stop MicroK8s
microk8s stop

# Reset cluster
microk8s reset

# Start fresh
microk8s start
microk8s enable dns storage

# Reinstall components
```

### Backup and Restore

```bash
# Backup all resources
kubectl get all --all-namespaces -o yaml > cluster-backup.yaml

# Backup PVs data
sudo tar -czf pv-backup.tar.gz /var/snap/microk8s/common/default-storage/

# Restore
kubectl apply -f cluster-backup.yaml

# Restore PV data
sudo tar -xzf pv-backup.tar.gz -C /
```

### Database Recovery (Airflow)

```bash
# Backup database
kubectl exec -n airflow <postgres-pod> -- pg_dump -U airflow airflow > airflow-db-backup.sql

# Restore database
kubectl exec -i -n airflow <postgres-pod> -- psql -U airflow airflow < airflow-db-backup.sql
```

## Diagnostic Commands Reference

```bash
# Cluster info
kubectl cluster-info
kubectl version
kubectl get nodes
kubectl get componentstatuses

# Resource usage
kubectl top nodes
kubectl top pods --all-namespaces

# Events
kubectl get events --all-namespaces --sort-by='.lastTimestamp'

# Logs
kubectl logs -n <namespace> <pod-name>
kubectl logs -n <namespace> <pod-name> --previous
kubectl logs -n <namespace> <pod-name> -c <container-name>

# Describe resources
kubectl describe pod -n <namespace> <pod-name>
kubectl describe node <node-name>

# Execute commands in pods
kubectl exec -it -n <namespace> <pod-name> -- /bin/bash
kubectl exec -n <namespace> <pod-name> -- <command>

# Port forwarding
kubectl port-forward -n <namespace> <pod-name> <local-port>:<pod-port>

# Copy files
kubectl cp <namespace>/<pod-name>:<pod-path> <local-path>
kubectl cp <local-path> <namespace>/<pod-name>:<pod-path>
```

---

**Previous**: [Monitoring & Dashboards](10-monitoring-dashboards.md)  
**Next**: [Maintenance & Operations](12-maintenance.md)
