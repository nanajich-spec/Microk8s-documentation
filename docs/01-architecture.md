# Architecture Overview

## System Architecture

### High-Level Architecture

```mermaid
graph TB
    subgraph Host["Host System - Ubuntu 22.04/WSL2"]
        subgraph MicroK8s["MicroK8s Cluster"]
            subgraph ArgoCD_NS["argocd namespace"]
                ArgoCD[ArgoCD Server]
                RepoServer[Repo Server]
                AppController[Application Controller]
            end
            
            subgraph Airflow_NS["airflow namespace"]
                Scheduler[Airflow Scheduler]
                Webserver[Airflow Webserver]
                Worker[Airflow Workers]
                PostgreSQL[(PostgreSQL)]
                Redis[(Redis)]
                StatsD[StatsD Exporter]
            end
            
            subgraph Monitoring_NS["monitoring namespace"]
                Prometheus[Prometheus]
                Grafana[Grafana]
                Alertmanager[Alertmanager]
                KubeState[Kube-State-Metrics]
                NodeExporter[Node Exporter]
            end
            
            subgraph Storage["Storage Layer"]
                HostPath[HostPath Provisioner]
                PV1[PersistentVolumes]
                PVC1[PersistentVolumeClaims]
            end
        end
    end
    
    GitHub[GitHub Repositories]
    Teams[Microsoft Teams]
    Users[Users/Browsers]
    
    GitHub -->|GitOps Pull| ArgoCD
    ArgoCD -->|Deploy| Airflow_NS
    ArgoCD -->|Deploy| Monitoring_NS
    
    Airflow_NS -->|Metrics| Prometheus
    MicroK8s -->|System Metrics| Prometheus
    Prometheus -->|Alerts| Alertmanager
    Prometheus -->|Query| Grafana
    Alertmanager -->|Notify| Teams
    
    Users -->|Access| ArgoCD
    Users -->|Access| Webserver
    Users -->|Access| Grafana
    Users -->|View Alerts| Alertmanager
    
    Storage -->|Persist| PostgreSQL
    Storage -->|Persist| Prometheus
    Storage -->|Persist| Grafana
```

## Component Architecture

### 1. Infrastructure Layer

#### MicroK8s Cluster
- **Purpose**: Lightweight Kubernetes distribution
- **Components**:
  - Single-node cluster (expandable to multi-node)
  - Built-in addons: DNS, Storage, MetalLB
  - Kubernetes version: 1.31.4

#### Storage Architecture
```
Host Filesystem (/var/snap/microk8s/common/default-storage)
    │
    ├── PersistentVolumes (hostpath-provisioner)
    │   ├── airflow-postgres-pv
    │   ├── prometheus-pv
    │   └── grafana-pv
    │
    └── Dynamic Provisioning
        └── StorageClass: microk8s-hostpath
```

### 2. GitOps Layer (ArgoCD)

```mermaid
graph LR
    subgraph ArgoCD["ArgoCD Components"]
        APIServer[API Server<br/>:8080]
        RepoServer[Repository Server<br/>Git Sync]
        Controller[Application Controller<br/>K8s Reconciler]
        Redis[(Redis<br/>Cache)]
    end
    
    GitHub[GitHub Repos] -->|Pull| RepoServer
    RepoServer -->|Parse| Controller
    Controller -->|Apply| K8s[Kubernetes API]
    APIServer <-->|State| Redis
```

**ArgoCD Responsibilities**:
- Continuous deployment from Git
- Application lifecycle management
- Drift detection and auto-sync
- Multi-repo support

**Deployed Applications**:
- Airflow (via Helm)
- Prometheus Stack (via Helm)
- Custom manifests

### 3. Workflow Layer (Apache Airflow)

```mermaid
graph TB
    subgraph Airflow["Airflow Architecture"]
        Web[Webserver<br/>:8080<br/>UI & API]
        Sched[Scheduler<br/>DAG Parsing<br/>Task Scheduling]
        Work1[Worker Pod 1<br/>KubernetesExecutor]
        Work2[Worker Pod 2<br/>KubernetesExecutor]
        
        subgraph Data["Data Layer"]
            PG[(PostgreSQL<br/>Metadata DB)]
            Redis[(Redis<br/>Celery Backend)]
        end
        
        StatsD[StatsD Exporter<br/>:9102<br/>Metrics]
    end
    
    Web -->|Read/Write| PG
    Sched -->|Read/Write| PG
    Sched -->|Schedule| Work1
    Sched -->|Schedule| Work2
    Work1 -->|Report| PG
    Work2 -->|Report| PG
    
    Web -->|Metrics| StatsD
    Sched -->|Metrics| StatsD
    Work1 -->|Metrics| StatsD
    Work2 -->|Metrics| StatsD
```

**Airflow Components**:

| Component | Replicas | Resources | Purpose |
|-----------|----------|-----------|---------|
| Webserver | 1 | 1 CPU, 1Gi | UI and REST API |
| Scheduler | 1 | 1 CPU, 1Gi | DAG parsing, task scheduling |
| Workers | 2 | 1 CPU, 2Gi | Task execution (KubernetesExecutor) |
| PostgreSQL | 1 | 100m CPU, 256Mi | Metadata storage |
| Redis | 1 | 100m CPU, 128Mi | Celery backend (optional) |
| StatsD | 1 | 50m CPU, 128Mi | Metrics export to Prometheus |

**Airflow Volumes**:
- PostgreSQL Data: 8Gi PVC (hostpath)
- DAGs: ConfigMap mounted as volume
- Logs: EmptyDir (ephemeral)

### 4. Monitoring Layer (Prometheus Stack)

```mermaid
graph TB
    subgraph Sources["Metric Sources"]
        K8s[Kubernetes API<br/>kube-state-metrics]
        Nodes[Node Exporter<br/>:9100]
        Pods[Pod Metrics<br/>cAdvisor]
        Airflow[Airflow StatsD<br/>:9102]
        Custom[Custom Exporters]
    end
    
    subgraph Prometheus["Prometheus Ecosystem"]
        Prom[Prometheus<br/>:9090<br/>Metrics DB]
        Rules[Alert Rules<br/>PrometheusRule CRDs]
        AM[Alertmanager<br/>:9093<br/>Alert Routing]
    end
    
    subgraph Visualization["Visualization"]
        Grafana[Grafana<br/>:3000<br/>Dashboards]
        Dash1[Kubernetes Dashboard]
        Dash2[Airflow DAG Metrics]
        Dash3[System Metrics]
    end
    
    subgraph Notifications["Notifications"]
        Teams[Microsoft Teams<br/>Webhook]
    end
    
    K8s -->|Scrape| Prom
    Nodes -->|Scrape| Prom
    Pods -->|Scrape| Prom
    Airflow -->|Scrape| Prom
    Custom -->|Scrape| Prom
    
    Prom -->|Evaluate| Rules
    Rules -->|Fire| AM
    AM -->|Route| Teams
    
    Prom <-->|Query| Grafana
    Grafana -->|Display| Dash1
    Grafana -->|Display| Dash2
    Grafana -->|Display| Dash3
```

**Prometheus Stack Components**:

| Component | Port | Replicas | Purpose |
|-----------|------|----------|---------|
| Prometheus | 9090 | 1 | Time-series metrics database |
| Alertmanager | 9093 | 1 | Alert aggregation and routing |
| Grafana | 3000 | 1 | Dashboard and visualization |
| Kube-State-Metrics | 8080 | 1 | K8s object metrics |
| Node Exporter | 9100 | DaemonSet | Node-level metrics |
| Prometheus Operator | 8080 | 1 | CRD management |

**Monitoring Volumes**:
- Prometheus: 50Gi PVC (metrics retention)
- Grafana: 10Gi PVC (dashboards, users, settings)
- Alertmanager: 2Gi PVC (alert state)

## Network Architecture

### Service Exposure

```
┌────────────────────────────────────────────────────────┐
│                    NodePort Services                    │
├────────────────────────────────────────────────────────┤
│ Service          │ Internal Port │ NodePort │ Protocol │
├──────────────────┼───────────────┼──────────┼──────────┤
│ ArgoCD Server    │ 80, 443       │ 30080    │ HTTP/S   │
│ Airflow Web      │ 8080          │ 30081    │ HTTP     │
│ Grafana          │ 3000          │ 30030    │ HTTP     │
│ Prometheus       │ 9090          │ 30090    │ HTTP     │
│ Alertmanager     │ 9093          │ 30093    │ HTTP     │
└──────────────────┴───────────────┴──────────┴──────────┘
```

### Internal Communication

```mermaid
graph LR
    subgraph External["External Access"]
        Browser[Web Browser<br/>172.28.229.33:300XX]
    end
    
    subgraph K8s["Kubernetes Cluster Network"]
        subgraph Services["ClusterIP Services"]
            ArgoSvc[argocd-server.argocd.svc]
            AirflowSvc[airflow-webserver.airflow.svc]
            PromSvc[prometheus.monitoring.svc]
            GrafanaSvc[grafana.monitoring.svc]
            AMSvc[alertmanager.monitoring.svc]
        end
        
        subgraph DNS["CoreDNS"]
            DNS[Service Discovery]
        end
        
        NodePort[NodePort Mapping]
    end
    
    Browser -->|30080| NodePort
    Browser -->|30081| NodePort
    Browser -->|30030| NodePort
    Browser -->|30090| NodePort
    Browser -->|30093| NodePort
    
    NodePort --> ArgoSvc
    NodePort --> AirflowSvc
    NodePort --> GrafanaSvc
    NodePort --> PromSvc
    NodePort --> AMSvc
    
    Services <-->|Resolve| DNS
```

## Data Flow

### 1. Deployment Flow (GitOps)

```
Developer Push
    ↓
GitHub Repository
    ↓
ArgoCD Repo Server (Poll/Webhook)
    ↓
ArgoCD Application Controller
    ↓
Kubernetes API
    ↓
Resources Created/Updated
    ↓
Application Running
```

### 2. Airflow Workflow Execution

```
DAG File (Git/ConfigMap)
    ↓
Scheduler Parses DAG
    ↓
Task Scheduled
    ↓
KubernetesExecutor Creates Pod
    ↓
Task Executes in Pod
    ↓
Task Result → PostgreSQL
    ↓
Metrics → StatsD → Prometheus
    ↓
Logs → Stdout/Logging
```

### 3. Monitoring & Alerting Flow

```
Application/System Events
    ↓
Metrics Exported (StatsD, Node Exporter, etc.)
    ↓
Prometheus Scrapes (Every 30s)
    ↓
Metrics Stored in TSDB
    ↓
Alert Rules Evaluated
    ↓
Alert Triggered
    ↓
Alertmanager Receives Alert
    ↓
Alert Grouped/Routed
    ↓
Notification Sent (Teams/Email)
```

## Security Architecture

### Authentication & Authorization

```mermaid
graph TD
    subgraph Auth["Authentication Methods"]
        ArgoAuth[ArgoCD: Admin/Local Users]
        AirflowAuth[Airflow: Basic Auth]
        GrafanaAuth[Grafana: Admin/Viewer]
        K8sAuth[Kubernetes RBAC]
    end
    
    subgraph RBAC["Role-Based Access Control"]
        ArgoRBAC[ArgoCD RBAC Policies]
        K8sRBAC[K8s ServiceAccounts]
        GrafanaRBAC[Grafana Roles]
    end
    
    subgraph Secrets["Secret Management"]
        K8sSecrets[Kubernetes Secrets]
        PG_Secret[PostgreSQL Credentials]
        Git_Secret[Git Repository Tokens]
        Webhook_Secret[Teams Webhook URL]
    end
    
    ArgoAuth --> ArgoRBAC
    AirflowAuth --> K8sRBAC
    GrafanaAuth --> GrafanaRBAC
    
    K8sRBAC --> K8sSecrets
    K8sSecrets --> PG_Secret
    K8sSecrets --> Git_Secret
    K8sSecrets --> Webhook_Secret
```

### Network Policies (Optional)

```yaml
# Example: Restrict Airflow namespace
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: airflow-network-policy
  namespace: airflow
spec:
  podSelector:
    matchLabels:
      app: airflow
  policyTypes:
  - Ingress
  - Egress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          name: monitoring
    - namespaceSelector:
        matchLabels:
          name: airflow
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          name: airflow
```

## Scalability Considerations

### Horizontal Scaling

| Component | Scalable | Method | Constraints |
|-----------|----------|--------|-------------|
| Airflow Workers | ✅ Yes | `kubectl scale` | Limited by node resources |
| Prometheus | ❌ No | Federation for multi-cluster | Single instance per cluster |
| Grafana | ✅ Yes | Multiple replicas | Needs shared DB |
| ArgoCD Repo Server | ✅ Yes | `spec.repo.replicas` | Increases Git sync capacity |

### Vertical Scaling

Resource limits can be adjusted in Helm values or deployment manifests:

```yaml
resources:
  requests:
    cpu: 500m
    memory: 512Mi
  limits:
    cpu: 2000m
    memory: 2Gi
```

## Backup Strategy

### Critical Data

1. **Persistent Volumes**
   - Location: `/var/snap/microk8s/common/default-storage/`
   - Backup: Snapshot or rsync to remote storage

2. **Kubernetes Resources**
   - Export: `kubectl get all --all-namespaces -o yaml > backup.yaml`
   - GitOps: All manifests in Git (ArgoCD pattern)

3. **Databases**
   - PostgreSQL: `pg_dump` scheduled via CronJob
   - Prometheus: Remote write to long-term storage

## High Availability (HA) Options

For production, consider:

1. **Multi-node MicroK8s cluster**
   ```bash
   microk8s add-node
   ```

2. **External databases**
   - Managed PostgreSQL (AWS RDS, Azure Database)
   - External Redis cluster

3. **Prometheus federation**
   - Multiple Prometheus instances
   - Thanos for long-term storage

4. **Load balancing**
   - MetalLB for LoadBalancer services
   - Ingress controller (nginx, traefik)

---

**Next**: [Prerequisites](02-prerequisites.md)
