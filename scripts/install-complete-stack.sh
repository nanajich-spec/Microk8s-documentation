#!/bin/bash
# Complete MicroK8s Stack Installation Script
# This script automates the entire installation process

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
MICROK8S_CHANNEL="1.31/stable"
NODE_IP=$(hostname -I | awk '{print $1}')

# Functions
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check if snap is installed
    if ! command -v snap &> /dev/null; then
        log_error "snap is not installed. Please install snapd first."
        exit 1
    fi
    
    # Check available disk space (minimum 50GB)
    AVAILABLE_SPACE=$(df / | awk 'NR==2 {print $4}')
    if [ "$AVAILABLE_SPACE" -lt 52428800 ]; then
        log_warn "Less than 50GB available disk space"
    fi
    
    # Check available memory (minimum 8GB)
    AVAILABLE_MEM=$(free -g | awk '/^Mem:/{print $2}')
    if [ "$AVAILABLE_MEM" -lt 8 ]; then
        log_warn "Less than 8GB RAM available"
    fi
    
    log_info "Prerequisites check complete"
}

install_microk8s() {
    log_info "Installing MicroK8s..."
    
    # Install MicroK8s
    sudo snap install microk8s --classic --channel=$MICROK8S_CHANNEL
    
    # Add user to microk8s group
    sudo usermod -a -G microk8s $USER
    
    # Wait for MicroK8s to be ready
    sudo microk8s status --wait-ready
    
    # Create kubectl alias
    sudo snap alias microk8s.kubectl kubectl
    
    log_info "MicroK8s installed successfully"
}

enable_addons() {
    log_info "Enabling MicroK8s addons..."
    
    # Enable DNS
    microk8s enable dns
    sleep 30
    
    # Enable storage
    microk8s enable storage
    sleep 10
    
    # Enable MetalLB (optional)
    read -p "Enable MetalLB? (y/n): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        read -p "Enter IP range (e.g., 10.64.140.43-10.64.140.49): " IP_RANGE
        microk8s enable metallb:$IP_RANGE
    fi
    
    log_info "Addons enabled successfully"
}

install_argocd() {
    log_info "Installing ArgoCD..."
    
    # Create namespace
    kubectl create namespace argocd || true
    
    # Install ArgoCD
    kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
    
    # Wait for pods
    kubectl wait --for=condition=Ready pods --all -n argocd --timeout=300s
    
    # Patch service to NodePort
    kubectl patch svc argocd-server -n argocd -p '{"spec": {"type": "NodePort", "ports": [{"port": 80, "nodePort": 30080, "name": "http"}, {"port": 443, "nodePort": 30443, "name": "https"}]}}'
    
    # Get admin password
    ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d)
    
    log_info "ArgoCD installed successfully"
    log_info "ArgoCD URL: http://$NODE_IP:30080"
    log_info "Username: admin"
    log_info "Password: $ARGOCD_PASSWORD"
}

install_airflow() {
    log_info "Installing Apache Airflow..."
    
    # Add Helm repo
    helm repo add apache-airflow https://airflow.apache.org
    helm repo update
    
    # Create namespace
    kubectl create namespace airflow || true
    
    # Create values file
    cat > /tmp/airflow-values.yaml <<'EOF'
executor: "KubernetesExecutor"
webserver:
  service:
    type: NodePort
    ports:
      - name: airflow-ui
        port: 8080
        nodePort: 30081
postgresql:
  enabled: true
  auth:
    password: airflow
statsd:
  enabled: true
defaultUser:
  username: admin
  password: admin
EOF
    
    # Install Airflow
    helm install airflow apache-airflow/airflow \
        --namespace airflow \
        --values /tmp/airflow-values.yaml \
        --timeout 10m
    
    log_info "Airflow installed successfully"
    log_info "Airflow URL: http://$NODE_IP:30081"
    log_info "Username: admin"
    log_info "Password: admin"
}

install_prometheus_stack() {
    log_info "Installing Prometheus Stack..."
    
    # Add Helm repo
    helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
    helm repo update
    
    # Create namespace
    kubectl create namespace monitoring || true
    
    # Get Teams webhook URL
    read -p "Enter Microsoft Teams webhook URL (or press Enter to skip): " TEAMS_WEBHOOK
    
    # Create values file
    cat > /tmp/prometheus-values.yaml <<EOF
prometheus:
  prometheusSpec:
    retention: 15d
    storageSpec:
      volumeClaimTemplate:
        spec:
          storageClassName: microk8s-hostpath
          accessModes: ["ReadWriteOnce"]
          resources:
            requests:
              storage: 50Gi
  service:
    type: NodePort
    nodePort: 30090

alertmanager:
  service:
    type: NodePort
    nodePort: 30093
  config:
    receivers:
    - name: 'teams-notifications'
      webhook_configs:
      - url: '${TEAMS_WEBHOOK:-https://example.com/webhook}'
        send_resolved: true

grafana:
  adminPassword: admin
  persistence:
    enabled: true
    storageClassName: microk8s-hostpath
    size: 10Gi
  service:
    type: NodePort
    nodePort: 30030
EOF
    
    # Install Prometheus Stack
    helm install prometheus-stack prometheus-community/kube-prometheus-stack \
        --namespace monitoring \
        --values /tmp/prometheus-values.yaml \
        --timeout 10m
    
    log_info "Prometheus Stack installed successfully"
    log_info "Prometheus URL: http://$NODE_IP:30090"
    log_info "Grafana URL: http://$NODE_IP:30030"
    log_info "Alertmanager URL: http://$NODE_IP:30093"
    log_info "Grafana Username: admin"
    log_info "Grafana Password: admin"
}

configure_airflow_monitoring() {
    log_info "Configuring Airflow metrics scraping..."
    
    # Create ServiceMonitor
    kubectl apply -f - <<'EOF'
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
    
    log_info "Airflow monitoring configured"
}

print_summary() {
    log_info "==================== Installation Complete ===================="
    echo
    echo "Access URLs (replace with your actual IP if different):"
    echo "  ArgoCD:       http://$NODE_IP:30080"
    echo "  Airflow:      http://$NODE_IP:30081"
    echo "  Grafana:      http://$NODE_IP:30030"
    echo "  Prometheus:   http://$NODE_IP:30090"
    echo "  Alertmanager: http://$NODE_IP:30093"
    echo
    echo "Default Credentials:"
    echo "  ArgoCD:   admin / (check argocd-initial-admin-secret)"
    echo "  Airflow:  admin / admin"
    echo "  Grafana:  admin / admin"
    echo
    echo "Useful Commands:"
    echo "  kubectl get pods --all-namespaces"
    echo "  kubectl get svc --all-namespaces"
    echo "  microk8s status"
    echo
    log_info "================================================================"
}

# Main installation flow
main() {
    log_info "Starting MicroK8s Stack Installation"
    log_info "This will install: MicroK8s, ArgoCD, Airflow, Prometheus, Grafana, Alertmanager"
    echo
    
    read -p "Continue with installation? (y/n): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "Installation cancelled"
        exit 0
    fi
    
    check_prerequisites
    install_microk8s
    enable_addons
    
    read -p "Install ArgoCD? (y/n): " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]] && install_argocd
    
    read -p "Install Airflow? (y/n): " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]] && install_airflow
    
    read -p "Install Prometheus Stack? (y/n): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        install_prometheus_stack
        
        if kubectl get namespace airflow &> /dev/null; then
            configure_airflow_monitoring
        fi
    fi
    
    print_summary
}

# Run main installation
main "$@"
