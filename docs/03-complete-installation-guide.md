# Complete MicroK8s Installation and Configuration Guide

This comprehensive guide covers the complete installation and configuration of MicroK8s with all components.

## Table of Contents
- [1. MicroK8s Installation](#1-microk8s-installation)
- [2. Storage Configuration](#2-storage-configuration)
- [3. ArgoCD Installation](#3-argocd-installation)
- [4. Apache Airflow Setup](#4-apache-airflow-setup)
- [5. Prometheus Stack Installation](#5-prometheus-stack-installation)
- [6. Grafana Configuration](#6-grafana-configuration)
- [7. Alertmanager Setup](#7-alertmanager-setup)

---

## 1. MicroK8s Installation

### Step 1.1: Install MicroK8s

```bash
# Install MicroK8s from snap (recommended channel: 1.31/stable)
sudo snap install microk8s --classic --channel=1.31/stable

# Check installation status
microk8s status --wait-ready

# Verify version
microk8s version
```

### Step 1.2: Configure User Permissions

```bash
# Add current user to microk8s group
sudo usermod -a -G microk8s $USER

# Create .kube directory
mkdir -p ~/.kube

# Change ownership
sudo chown -R $USER ~/.kube

# Apply group membership (or logout/login)
newgrp microk8s

# Verify access
microk8s kubectl get nodes
```

### Step 1.3: Create Kubectl Alias

```bash
# Add to ~/.bashrc or ~/.zshrc
echo "alias kubectl='microk8s kubectl'" >> ~/.bashrc
source ~/.bashrc

# Or create symbolic link
sudo snap alias microk8s.kubectl kubectl

# Test
kubectl get nodes
```

### Step 1.4: Enable Required Addons

```bash
# Enable DNS addon (required for service discovery)
microk8s enable dns
sleep 30  # Wait for DNS pods

# Enable storage addon (hostpath provisioner)
microk8s enable storage

# Enable MetalLB (optional, for LoadBalancer services)
microk8s enable metallb:10.64.140.43-10.64.140.49

# Verify addons
microk8s status

# Check addon pods
kubectl get pods -n kube-system
```

### Step 1.5: Configure kubectl Context

```bash
# Export kubeconfig
microk8s config > ~/.kube/config

# Verify context
kubectl config get-contexts

# Set current context
kubectl config use-context microk8s
```

### Step 1.6: Verification

```bash
# Check cluster info
kubectl cluster-info

# Check nodes
kubectl get nodes -o wide

# Check system pods
kubectl get pods --all-namespaces

# Check storage class
kubectl get storageclass

# Expected output:
# NAME                          PROVISIONER            RECLAIMPOLICY
# microk8s-hostpath (default)   microk8s.io/hostpath   Delete
```

---

## 2. Storage Configuration

### Step 2.1: Understanding Storage

MicroK8s uses **hostpath-provisioner** for dynamic storage:

- **StorageClass**: `microk8s-hostpath`
- **Provisioner**: `microk8s.io/hostpath`
- **Base Path**: `/var/snap/microk8s/common/default-storage/`
- **Reclaim Policy**: Delete (PV deleted when PVC is deleted)

### Step 2.2: Create Custom StorageClass (Optional)

```bash
kubectl apply -f - <<EOF
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: local-storage
provisioner: microk8s.io/hostpath
reclaimPolicy: Retain
volumeBindingMode: WaitForFirstConsumer
EOF
```

### Step 2.3: Pre-create PVs for Static Provisioning (Optional)

For critical data with specific retention needs:

```yaml
# airflow-postgres-pv.yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: airflow-postgres-pv
spec:
  capacity:
    storage: 10Gi
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: microk8s-hostpath
  hostPath:
    path: /var/snap/microk8s/common/default-storage/airflow-postgres
    type: DirectoryOrCreate
```

### Step 2.4: Verify Storage

```bash
# List storage classes
kubectl get sc

# List persistent volumes
kubectl get pv

# List persistent volume claims (all namespaces)
kubectl get pvc --all-namespaces

# Check storage location on host
ls -la /var/snap/microk8s/common/default-storage/
```

### Step 2.5: Storage Quota (Optional)

Set namespace resource quotas:

```bash
kubectl create namespace airflow

kubectl apply -f - <<EOF
apiVersion: v1
kind: ResourceQuota
metadata:
  name: airflow-storage-quota
  namespace: airflow
spec:
  hard:
    requests.storage: "50Gi"
    persistentvolumeclaims: "10"
EOF
```

---

## 3. ArgoCD Installation

### Step 3.1: Create Namespace

```bash
kubectl create namespace argocd
```

### Step 3.2: Install ArgoCD

```bash
# Install ArgoCD (stable version)
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# Wait for pods to be ready
kubectl wait --for=condition=Ready pods --all -n argocd --timeout=300s

# Check installation
kubectl get pods -n argocd
```

### Step 3.3: Expose ArgoCD Server

```bash
# Patch service to use NodePort
kubectl patch svc argocd-server -n argocd -p '{"spec": {"type": "NodePort", "ports": [{"port": 80, "nodePort": 30080, "name": "http"}, {"port": 443, "nodePort": 30443, "name": "https"}]}}'

# Verify service
kubectl get svc -n argocd argocd-server
```

### Step 3.4: Get Initial Admin Password

```bash
# Get admin password
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d && echo

# Save password to file
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d > ~/argocd-admin-password.txt

# Access ArgoCD
# URL: http://your-ip:30080
# Username: admin
# Password: (from above command)
```

### Step 3.5: Install ArgoCD CLI (Optional)

```bash
# Download CLI
curl -sSL -o argocd https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64

# Make executable
chmod +x argocd
sudo mv argocd /usr/local/bin/

# Login via CLI
argocd login localhost:30080 --insecure --username admin --password $(cat ~/argocd-admin-password.txt)

# Verify
argocd version
```

### Step 3.6: Add Git Repository

```bash
# Add repository via CLI
argocd repo add https://github.com/nanajich-spec/airflow-k8s-manifests-.git \
  --type git \
  --name airflow-manifests

# Or add via UI:
# Settings → Repositories → Connect Repo
```

### Step 3.7: Create Application

```bash
# Create Airflow application
argocd app create airflow \
  --repo https://github.com/nanajich-spec/airflow-k8s-manifests-.git \
  --path . \
  --dest-server https://kubernetes.default.svc \
  --dest-namespace airflow \
  --sync-policy automated \
  --auto-prune \
  --self-heal

# Or create via UI:
# Applications → New App
```

---

## 4. Apache Airflow Setup

### Step 4.1: Add Helm Repository

```bash
# Add Apache Airflow Helm repository
helm repo add apache-airflow https://airflow.apache.org
helm repo update

# Search for chart
helm search repo apache-airflow/airflow
```

### Step 4.2: Create Namespace

```bash
kubectl create namespace airflow
```

### Step 4.3: Create Values File

```bash
cat > ~/airflow-values.yaml <<'EOF'
# Airflow Helm Chart Values

# Executor: KubernetesExecutor for dynamic scaling
executor: "KubernetesExecutor"

# Airflow configuration
config:
  core:
    dags_folder: /opt/airflow/dags
    load_examples: 'False'
  webserver:
    expose_config: 'True'
    enable_proxy_fix: 'True'
  metrics:
    statsd_on: 'True'
    statsd_host: airflow-statsd
    statsd_port: 9125

# Webserver
webserver:
  replicas: 1
  resources:
    requests:
      cpu: 100m
      memory: 256Mi
    limits:
      cpu: 1000m
      memory: 1Gi
  service:
    type: NodePort
    ports:
      - name: airflow-ui
        port: 8080
        nodePort: 30081

# Scheduler
scheduler:
  replicas: 1
  resources:
    requests:
      cpu: 500m
      memory: 512Mi
    limits:
      cpu: 1000m
      memory: 1Gi

# Workers (KubernetesExecutor creates pods dynamically)
workers:
  replicas: 0  # Not used with KubernetesExecutor
  resources:
    requests:
      cpu: 500m
      memory: 1Gi
    limits:
      cpu: 2000m
      memory: 2Gi

# PostgreSQL (metadata database)
postgresql:
  enabled: true
  auth:
    username: airflow
    password: airflow
    database: airflow
  primary:
    persistence:
      enabled: true
      size: 8Gi
      storageClass: microk8s-hostpath
    resources:
      requests:
        cpu: 100m
        memory: 256Mi

# Redis (for Celery, optional with KubernetesExecutor)
redis:
  enabled: true
  auth:
    enabled: false
  master:
    persistence:
      enabled: true
      size: 1Gi
      storageClass: microk8s-hostpath
    resources:
      requests:
        cpu: 50m
        memory: 128Mi

# StatsD for Prometheus metrics
statsd:
  enabled: true
  resources:
    requests:
      cpu: 50m
      memory: 128Mi
  service:
    type: ClusterIP
    ports:
      - name: statsd
        protocol: UDP
        port: 9125
      - name: metrics
        protocol: TCP
        port: 9102

# DAGs persistence
dags:
  persistence:
    enabled: false  # Use GitSync or ConfigMap instead
  gitSync:
    enabled: false  # Configure if using Git for DAGs

# Logs
logs:
  persistence:
    enabled: false  # Use remote logging for production

# Default user
webserverSecretKey: "airflow-secret-key-change-this"
defaultUser:
  enabled: true
  role: Admin
  username: admin
  email: admin@example.com
  firstName: Admin
  lastName: User
  password: admin
EOF
```

### Step 4.4: Install Airflow

```bash
# Install using Helm
helm install airflow apache-airflow/airflow \
  --namespace airflow \
  --values ~/airflow-values.yaml \
  --timeout 10m

# Watch installation
kubectl get pods -n airflow -w

# Check all resources
kubectl get all -n airflow
```

### Step 4.5: Verify Installation

```bash
# Check pods (should see webserver, scheduler, postgres, redis, statsd)
kubectl get pods -n airflow

# Check services
kubectl get svc -n airflow

# Get webserver URL
kubectl get svc -n airflow airflow-webserver -o jsonpath='{.spec.ports[0].nodePort}' && echo

# Access Airflow UI
# URL: http://your-ip:30081
# Username: admin
# Password: admin
```

### Step 4.6: Deploy Sample DAG

```bash
# Create ConfigMap with sample DAG
kubectl create configmap -n airflow sample-dag --from-file=- <<EOF
from airflow import DAG
from airflow.operators.bash import BashOperator
from datetime import datetime, timedelta

default_args = {
    'owner': 'airflow',
    'depends_on_past': False,
    'start_date': datetime(2024, 1, 1),
    'email_on_failure': False,
    'email_on_retry': False,
    'retries': 1,
    'retry_delay': timedelta(minutes=5),
}

dag = DAG(
    'sample_dag',
    default_args=default_args,
    description='A simple sample DAG',
    schedule_interval=timedelta(days=1),
    catchup=False,
)

t1 = BashOperator(
    task_id='print_date',
    bash_command='date',
    dag=dag,
)

t2 = BashOperator(
    task_id='sleep',
    bash_command='sleep 5',
    dag=dag,
)

t3 = BashOperator(
    task_id='print_hello',
    bash_command='echo "Hello from Airflow!"',
    dag=dag,
)

t1 >> t2 >> t3
EOF

# Mount ConfigMap to scheduler
kubectl patch deployment -n airflow airflow-scheduler --type='json' -p='[{
  "op": "add",
  "path": "/spec/template/spec/volumes/-",
  "value": {"name": "sample-dag", "configMap": {"name": "sample-dag"}}
},{
  "op": "add",
  "path": "/spec/template/spec/containers/0/volumeMounts/-",
  "value": {"name": "sample-dag", "mountPath": "/opt/airflow/dags/sample_dag.py", "subPath": "sample_dag.py"}
}]'
```

---

## 5. Prometheus Stack Installation

### Step 5.1: Add Helm Repository

```bash
# Add Prometheus Community Helm repository
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

# Search for chart
helm search repo prometheus-community/kube-prometheus-stack
```

### Step 5.2: Create Namespace

```bash
kubectl create namespace monitoring
```

### Step 5.3: Create Values File

```bash
cat > ~/prometheus-values.yaml <<'EOF'
# Prometheus Stack Helm Chart Values

# Prometheus
prometheus:
  prometheusSpec:
    retention: 15d
    retentionSize: "45GB"
    resources:
      requests:
        cpu: 500m
        memory: 2Gi
      limits:
        cpu: 2000m
        memory: 4Gi
    storageSpec:
      volumeClaimTemplate:
        spec:
          storageClassName: microk8s-hostpath
          accessModes: ["ReadWriteOnce"]
          resources:
            requests:
              storage: 50Gi
    serviceMonitorSelector: {}
    podMonitorSelector: {}
    ruleSelector: {}
  service:
    type: NodePort
    nodePort: 30090

# Alertmanager
alertmanager:
  alertmanagerSpec:
    resources:
      requests:
        cpu: 100m
        memory: 128Mi
      limits:
        cpu: 500m
        memory: 512Mi
    storage:
      volumeClaimTemplate:
        spec:
          storageClassName: microk8s-hostpath
          accessModes: ["ReadWriteOnce"]
          resources:
            requests:
              storage: 2Gi
  service:
    type: NodePort
    nodePort: 30093
  config:
    global:
      resolve_timeout: 5m
    route:
      group_by: ['alertname', 'cluster', 'service']
      group_wait: 30s
      group_interval: 5m
      repeat_interval: 4h
      receiver: 'teams-notifications'
      routes:
      - match:
          alertname: Watchdog
        receiver: 'null'
      - match:
          alertname: InfoInhibitor
        receiver: 'null'
      - match_re:
          severity: warning|critical
        receiver: 'teams-notifications'
        continue: true
    inhibit_rules:
    - source_match:
        severity: 'critical'
      target_match:
        severity: 'warning'
      equal: ['alertname', 'namespace']
    receivers:
    - name: 'null'
    - name: 'teams-notifications'
      webhook_configs:
      - url: 'YOUR_TEAMS_WEBHOOK_URL_HERE'
        send_resolved: true

# Grafana
grafana:
  enabled: true
  adminPassword: admin
  persistence:
    enabled: true
    storageClassName: microk8s-hostpath
    size: 10Gi
  resources:
    requests:
      cpu: 100m
      memory: 256Mi
    limits:
      cpu: 500m
      memory: 512Mi
  service:
    type: NodePort
    nodePort: 30030
  sidecar:
    dashboards:
      enabled: true
      label: grafana_dashboard
    datasources:
      enabled: true
      label: grafana_datasource

# Node Exporter
nodeExporter:
  enabled: true

# Kube State Metrics
kubeStateMetrics:
  enabled: true

# Prometheus Operator
prometheusOperator:
  resources:
    requests:
      cpu: 100m
      memory: 128Mi
    limits:
      cpu: 500m
      memory: 512Mi
EOF
```

### Step 5.4: Install Prometheus Stack

```bash
# Install using Helm
helm install prometheus-stack prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --values ~/prometheus-values.yaml \
  --timeout 10m

# Watch installation
kubectl get pods -n monitoring -w

# Check all resources
kubectl get all -n monitoring
```

### Step 5.5: Verify Installation

```bash
# Check pods
kubectl get pods -n monitoring

# Check services
kubectl get svc -n monitoring

# Check storage
kubectl get pvc -n monitoring

# Access UIs:
# Prometheus: http://your-ip:30090
# Grafana: http://your-ip:30030 (admin/admin)
# Alertmanager: http://your-ip:30093
```

### Step 5.6: Configure Airflow Metrics Scraping

```bash
# Create ServiceMonitor for Airflow StatsD
kubectl apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: airflow-statsd-metrics
  namespace: airflow
  labels:
    component: metrics
spec:
  type: ClusterIP
  ports:
    - name: metrics
      port: 9102
      protocol: TCP
      targetPort: 9102
  selector:
    component: statsd
    app: airflow
---
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: airflow-metrics
  namespace: airflow
  labels:
    release: prometheus-stack
spec:
  selector:
    matchLabels:
      component: metrics
  endpoints:
    - port: metrics
      interval: 30s
      path: /metrics
EOF
```

---

## 6. Grafana Configuration

### Step 6.1: Access Grafana

```bash
# Get Grafana admin password (if not set in values)
kubectl get secret -n monitoring prometheus-stack-grafana -o jsonpath="{.data.admin-password}" | base64 -d && echo

# Access Grafana UI
# URL: http://your-ip:30030
# Username: admin
# Password: admin (or from secret)
```

### Step 6.2: Verify Datasources

Grafana should have Prometheus datasource auto-configured:

```bash
# Check datasources via API
curl -u admin:admin http://your-ip:30030/api/datasources
```

### Step 6.3: Import Dashboards

Create dashboard ConfigMaps:

```bash
# Kubernetes cluster monitoring dashboard
kubectl create configmap -n monitoring kubernetes-dashboard \
  --from-literal=kubernetes-dashboard.json='{
    "dashboard": {
      "title": "Kubernetes Cluster Monitoring",
      "panels": []
    }
  }' \
  --dry-run=client -o yaml | \
  kubectl label -f - grafana_dashboard=1 --local -o yaml | \
  kubectl apply -f -
```

Or import via UI:
1. Dashboards → Import
2. Enter dashboard ID: 315 (Kubernetes cluster monitoring)
3. Select Prometheus datasource
4. Click Import

### Step 6.4: Create Airflow Dashboard

See [Monitoring & Dashboards](#10-monitoring-dashboards) section for complete dashboard JSON.

### Step 6.5: Configure Alerting (Optional)

Grafana can also send alerts (in addition to Alertmanager):

1. Alerting → Contact points
2. Add contact point (Email, Teams, Slack, etc.)
3. Create notification policies
4. Create alert rules from dashboard panels

---

## 7. Alertmanager Setup

### Step 7.1: Update Alertmanager Configuration

Edit the configuration to add your Teams webhook:

```bash
# Get current config
kubectl get secret -n monitoring alertmanager-prometheus-stack-kube-prom-alertmanager -o yaml > /tmp/am-secret.yaml

# Edit configuration
# Replace YOUR_TEAMS_WEBHOOK_URL with actual webhook URL

kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Secret
metadata:
  name: alertmanager-prometheus-stack-kube-prom-alertmanager
  namespace: monitoring
type: Opaque
stringData:
  alertmanager.yaml: |
    global:
      resolve_timeout: 5m
    route:
      receiver: 'teams-notifications'
      group_by: ['alertname', 'cluster', 'service', 'namespace']
      group_wait: 30s
      group_interval: 5m
      repeat_interval: 4h
      routes:
      - match:
          alertname: Watchdog
        receiver: 'null'
      - match:
          alertname: InfoInhibitor
        receiver: 'null'
      - match_re:
          severity: warning|critical
        receiver: 'teams-notifications'
        continue: true
    inhibit_rules:
    - source_match:
        severity: 'critical'
      target_match_re:
        severity: 'warning|info'
      equal: ['namespace', 'alertname']
    - source_match:
        severity: 'warning'
      target_match:
        severity: 'info'
      equal: ['namespace', 'alertname']
    receivers:
    - name: 'null'
    - name: 'teams-notifications'
      webhook_configs:
      - url: 'https://your-org.webhook.office.com/webhookb2/YOUR-WEBHOOK-ID'
        send_resolved: true
EOF

# Reload Alertmanager
kubectl delete pod -n monitoring -l app.kubernetes.io/name=alertmanager
```

### Step 7.2: Create Alert Rules

```bash
# Create PrometheusRule for Airflow alerts
kubectl apply -f - <<'EOF'
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: airflow-alerts
  namespace: airflow
  labels:
    release: prometheus-stack
spec:
  groups:
  - name: airflow
    interval: 30s
    rules:
    - alert: AirflowPodDown
      expr: up{job="airflow"} == 0
      for: 5m
      labels:
        severity: critical
      annotations:
        summary: "Airflow pod is down"
        description: "Airflow pod {{ $labels.pod }} in namespace {{ $labels.namespace }} is down"
    
    - alert: AirflowDagFailed
      expr: increase(airflow_ti_finish{state="failed"}[5m]) > 0
      for: 1m
      labels:
        severity: warning
      annotations:
        summary: "Airflow DAG task failed"
        description: "Task {{ $labels.task_id }} in DAG {{ $labels.dag_id }} failed"
    
    - alert: HighMemoryUsage
      expr: container_memory_working_set_bytes{namespace="airflow"} / container_spec_memory_limit_bytes{namespace="airflow"} > 0.8
      for: 5m
      labels:
        severity: warning
      annotations:
        summary: "High memory usage detected"
        description: "Pod {{ $labels.pod }} memory usage is above 80%"
    
    - alert: PodCrashLooping
      expr: rate(kube_pod_container_status_restarts_total{namespace="airflow"}[15m]) > 0
      for: 5m
      labels:
        severity: critical
      annotations:
        summary: "Pod is crash looping"
        description: "Pod {{ $labels.pod }} is restarting frequently"
EOF
```

### Step 7.3: Verify Alertmanager

```bash
# Check Alertmanager status
curl -s http://your-ip:30093/api/v2/status | python3 -m json.tool

# Check active alerts
curl -s http://your-ip:30093/api/v2/alerts | python3 -m json.tool

# Or use kubectl
kubectl exec -n monitoring alertmanager-prometheus-stack-kube-prom-alertmanager-0 -c alertmanager -- \
  amtool alert --alertmanager.url=http://localhost:9093
```

### Step 7.4: Test Alerts

Create a test alert:

```bash
# Create a pod that will fail
kubectl run test-fail --image=busybox --restart=Never -n airflow -- /bin/sh -c "exit 1"

# Wait a few minutes and check alerts
# Should see alert in Alertmanager UI and Teams notification
```

---

**Continue to**: [Monitoring & Dashboards Guide](docs/10-monitoring-dashboards.md)

---

**Last Updated**: February 25, 2026
