# MicroK8s Production Setup - Complete Documentation

Complete guide for setting up a production-ready Kubernetes environment with MicroK8s, ArgoCD, Apache Airflow, Prometheus, Grafana, and Alertmanager.

## 📋 Table of Contents

1. [Architecture Overview](docs/01-architecture.md)
2. [Prerequisites](docs/02-prerequisites.md)
3. [MicroK8s Installation](docs/03-microk8s-installation.md)
4. [Storage Configuration](docs/04-storage-configuration.md)
5. [ArgoCD Installation](docs/05-argocd-installation.md)
6. [Apache Airflow Setup](docs/06-airflow-setup.md)
7. [Prometheus Stack Installation](docs/07-prometheus-stack.md)
8. [Grafana Configuration](docs/08-grafana-configuration.md)
9. [Alertmanager Setup](docs/09-alertmanager-setup.md)
10. [Monitoring & Dashboards](docs/10-monitoring-dashboards.md)
11. [Troubleshooting Guide](docs/11-troubleshooting.md)
12. [Maintenance & Operations](docs/12-maintenance.md)

## 🎯 What This Guide Covers

This documentation provides step-by-step instructions for deploying:

- **MicroK8s**: Lightweight Kubernetes cluster
- **ArgoCD**: GitOps continuous delivery
- **Apache Airflow**: Workflow orchestration (Helm chart)
- **Prometheus**: Metrics collection and alerting
- **Grafana**: Visualization and dashboards
- **Alertmanager**: Alert management and routing
- **Microsoft Teams**: Alert notifications

## 🏗️ System Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                        Host System                           │
│                   Ubuntu 22.04 / WSL2                        │
└───────────────────────────┬─────────────────────────────────┘
                            │
┌───────────────────────────▼─────────────────────────────────┐
│                        MicroK8s                              │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐     │
│  │  Namespaces  │  │   Addons     │  │   Storage    │     │
│  ├──────────────┤  ├──────────────┤  ├──────────────┤     │
│  │ • argocd     │  │ • dns        │  │ • hostpath   │     │
│  │ • airflow    │  │ • storage    │  │ • PV/PVC     │     │
│  │ • monitoring │  │ • metallb    │  │ • local vols │     │
│  └──────────────┘  └──────────────┘  └──────────────┘     │
└─────────────────────────────────────────────────────────────┘
           │                  │                  │
    ┌──────▼──────┐   ┌──────▼──────┐   ┌──────▼──────┐
    │   ArgoCD    │   │   Airflow   │   │ Prometheus  │
    │             │   │             │   │   Stack     │
    │ • Server    │   │ • Scheduler │   │             │
    │ • Repo Srv  │   │ • Webserver │   │ • Prometheus│
    │ • App Ctrl  │   │ • Workers   │   │ • Grafana   │
    │             │   │ • Postgres  │   │ • AlertMgr  │
    └─────────────┘   └─────────────┘   └─────────────┘
```

## 📊 Component Versions

| Component | Version | Purpose |
|-----------|---------|---------|
| MicroK8s | v1.31.4 | Kubernetes cluster |
| ArgoCD | v2.13.3 | GitOps deployment |
| Airflow | 8.11.0 (Helm) | Workflow orchestration |
| Airflow App | 2.10.4 | Airflow application |
| Prometheus | 2.58.4 | Metrics & alerting |
| Grafana | 12.4.0 | Visualization |
| Alertmanager | 0.31.1 | Alert routing |
| PostgreSQL | 17.2.0 | Airflow metadata DB |

## 🚀 Quick Start

For experienced users, here's the quick deployment sequence:

```bash
# 1. Install MicroK8s
sudo snap install microk8s --classic --channel=1.31/stable
sudo usermod -a -G microk8s $USER
newgrp microk8s

# 2. Enable addons
microk8s enable dns storage metallb:10.64.140.43-10.64.140.49

# 3. Install ArgoCD
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# 4. Install Airflow (Helm)
kubectl create namespace airflow
helm repo add apache-airflow https://airflow.apache.org
helm install airflow apache-airflow/airflow -n airflow

# 5. Install Prometheus Stack
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm install prometheus-stack prometheus-community/kube-prometheus-stack -n monitoring --create-namespace

# See detailed docs for configuration and customization
```

## 🔗 Access URLs

After complete setup:

| Service | URL | Credentials |
|---------|-----|-------------|
| ArgoCD | http://172.28.229.33:30080 | admin / (from secret) |
| Airflow | http://172.28.229.33:30081 | admin / admin |
| Grafana | http://172.28.229.33:30030 | admin / admin |
| Prometheus | http://172.28.229.33:30090 | - |
| Alertmanager | http://172.28.229.33:30093 | - |

## 📁 Repository Structure

```
Microk8s-documentation/
├── README.md                          # This file
├── docs/                              # Detailed documentation
│   ├── 01-architecture.md
│   ├── 02-prerequisites.md
│   ├── 03-microk8s-installation.md
│   ├── 04-storage-configuration.md
│   ├── 05-argocd-installation.md
│   ├── 06-airflow-setup.md
│   ├── 07-prometheus-stack.md
│   ├── 08-grafana-configuration.md
│   ├── 09-alertmanager-setup.md
│   ├── 10-monitoring-dashboards.md
│   ├── 11-troubleshooting.md
│   └── 12-maintenance.md
├── diagrams/                          # Architecture diagrams
│   ├── architecture.mmd              # Mermaid diagram source
│   ├── networking.mmd
│   ├── storage.mmd
│   └── monitoring-flow.mmd
├── configs/                           # Configuration files
│   ├── microk8s/
│   ├── argocd/
│   ├── airflow/
│   ├── prometheus/
│   ├── grafana/
│   └── alertmanager/
└── scripts/                           # Automation scripts
    ├── install-microk8s.sh
    ├── setup-argocd.sh
    ├── deploy-airflow.sh
    ├── setup-monitoring.sh
    └── backup-restore.sh
```

## 🎓 Learning Path

**Beginner** → Start with [Prerequisites](docs/02-prerequisites.md) and follow sequentially

**Intermediate** → Jump to specific components you need

**Advanced** → Use configs and scripts for automation

## 🤝 Contributing

Improvements and corrections welcome! Please submit issues or pull requests.

## 📝 License

This documentation is provided as-is for educational and production use.

## 🔍 Related Repositories

- Application Manifests: https://github.com/nanajich-spec/airflow-k8s-manifests-
- Monitoring GitOps: https://github.com/nanajich-spec/monitoring-gitops

---

**Last Updated**: February 25, 2026  
**Maintained By**: Infrastructure Team  
**Environment**: Ubuntu 22.04 LTS / WSL2
