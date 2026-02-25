# Prerequisites

## System Requirements

### Hardware Requirements

| Component | Minimum | Recommended | Notes |
|-----------|---------|-------------|-------|
| CPU | 4 cores | 8+ cores | More cores = more parallel tasks |
| RAM | 8 GB | 16+ GB | Airflow + Prometheus are memory-intensive |
| Disk | 50 GB | 100+ GB | For metrics retention and logs |
| Network | 1 Gbps | - | For container image pulls |

### Operating System

**Supported**:
- Ubuntu 22.04 LTS (Recommended)
- Ubuntu 20.04 LTS
- Debian 11+
- WSL2 on Windows (Ubuntu distribution)

**Not Recommended**:
- Ubuntu 18.04 (EOL soon)
- Other Linux distributions (may work but untested)

### Software Prerequisites

#### Required

```bash
# Check if snap is installed
snap version

# Check if systemd is running
systemctl --version

# Check available disk space
df -h /var/snap

# Check available memory
free -h
```

#### Optional but Recommended

- **Git**: For cloning repositories
  ```bash
  sudo apt update && sudo apt install -y git
  ```

- **kubectl**: Kubernetes CLI (MicroK8s includes microk8s kubectl)
  ```bash
  # Install standalone kubectl (optional)
  curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
  sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
  ```

- **Helm**: Package manager for Kubernetes
  ```bash
  curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
  ```

- **jq**: JSON processor for CLI operations
  ```bash
  sudo apt install -y jq
  ```

- **Python 3**: For scripts and utilities
  ```bash
  sudo apt install -y python3 python3-pip
  ```

## Network Requirements

### Ports to Open

If using a firewall, ensure these ports are accessible:

| Port | Protocol | Service | Required For |
|------|----------|---------|--------------|
| 16443 | TCP | Kubernetes API | Cluster management |
| 10250 | TCP | Kubelet | Node management |
| 10255 | TCP | Kubelet (read-only) | Monitoring |
| 30000-32767 | TCP | NodePort Services | External access |
| 10248-10260 | TCP | Kubernetes internal | Cluster communication |

**For this setup specifically**:
- 30080: ArgoCD UI
- 30081: Airflow UI
- 30030: Grafana UI
- 30090: Prometheus UI
- 30093: Alertmanager UI

### Firewall Configuration (UFW)

```bash
# Allow MicroK8s ports
sudo ufw allow 16443/tcp
sudo ufw allow 10250/tcp
sudo ufw allow 10255/tcp
sudo ufw allow 30000:32767/tcp

# Or allow all from localhost
sudo ufw allow from 127.0.0.1
sudo ufw allow from 172.0.0.0/8

# Enable firewall
sudo ufw enable
```

### DNS Requirements

- Internet access for pulling container images
- Access to following registries:
  - docker.io (Docker Hub)
  - registry.k8s.io (Kubernetes)
  - quay.io (Various operators)
  - ghcr.io (GitHub Container Registry)

## User Permissions

### Required Permissions

1. **Sudo access** for MicroK8s installation
2. **User added to microk8s group** for kubectl access
3. **Docker group** (optional, for local image building)

```bash
# Add user to microk8s group (after installation)
sudo usermod -a -G microk8s $USER
newgrp microk8s

# Verify group membership
groups
```

## WSL2 Specific Requirements (Windows Users)

### Enable WSL2

```powershell
# Run in PowerShell as Administrator
wsl --install
wsl --set-default-version 2

# Install Ubuntu
wsl --install -d Ubuntu-22.04
```

### WSL Configuration

Create `/etc/wsl.conf` in your WSL distribution:

```ini
[boot]
systemd=true

[network]
generateResolvConf=true

[interop]
enabled=true
appendWindowsPath=true
```

### Resource Allocation

Create/edit `%USERPROFILE%\.wslconfig`:

```ini
[wsl2]
memory=16GB
processors=8
swap=8GB
localhostForwarding=true
```

Restart WSL after changes:
```powershell
wsl --shutdown
```

## Pre-Installation Checklist

Before proceeding with installation, verify:

- [ ] Ubuntu 22.04 or compatible OS installed
- [ ] At least 8GB RAM available
- [ ] At least 50GB disk space available
- [ ] Internet connectivity working
- [ ] Sudo privileges available
- [ ] Snap daemon installed and running
- [ ] Ports 30000-32767 accessible (if needed externally)
- [ ] For WSL2: systemd enabled
- [ ] For WSL2: Resource limits configured

## Verification Commands

```bash
# Check OS version
lsb_release -a

# Check kernel version
uname -r

# Check available resources
echo "CPU Cores: $(nproc)"
echo "Memory: $(free -h | awk '/^Mem:/ {print $2}')"
echo "Disk Space: $(df -h / | awk 'NR==2 {print $4}')"

# Check snap
snap version

# Check systemd (should show active)
systemctl is-system-running

# Check internet connectivity
ping -c 3 google.com
curl -I https://docker.io
```

## Common Issues

### Issue: Snap not installed

```bash
# Install snapd
sudo apt update
sudo apt install -y snapd
sudo systemctl enable --now snapd.socket
```

### Issue: Insufficient disk space

```bash
# Clean up apt cache
sudo apt clean
sudo apt autoremove

# Clean snap caches
sudo snap set system refresh.retain=2

# Check large directories
du -sh /var/* | sort -hr | head -10
```

### Issue: Systemd not running (WSL2)

```bash
# Check if systemd is enabled
systemctl --version

# If not, add to /etc/wsl.conf
echo '[boot]' | sudo tee /etc/wsl.conf
echo 'systemd=true' | sudo tee -a /etc/wsl.conf

# Restart WSL from PowerShell
wsl --shutdown
```

### Issue: Memory constraints

```bash
# Check current memory usage
free -h

# Check what's using memory
ps aux --sort=-%mem | head -10

# For WSL2: Adjust .wslconfig
# Restart WSL after changes
```

## External Service Requirements

### GitHub Account (Optional but Recommended)

- For storing manifests and DAGs
- For ArgoCD GitOps integration
- Create repositories:
  - `airflow-k8s-manifests`: Airflow deployment configs
  - `monitoring-gitops`: Monitoring stack configs

### Microsoft Teams (For Alerts)

- Teams webhook URL for alert notifications
- Create incoming webhook in Teams channel:
  1. Go to Teams channel
  2. Click "..." → Connectors
  3. Add "Incoming Webhook"
  4. Copy webhook URL

### Container Registry (Optional)

If building custom images:
- Docker Hub account
- GitHub Container Registry
- Private registry

## Next Steps

Once prerequisites are met:

**Continue to**: [MicroK8s Installation](03-microk8s-installation.md)

## Additional Resources

- MicroK8s Documentation: https://microk8s.io/docs
- Kubernetes Documentation: https://kubernetes.io/docs/
- Ubuntu WSL Guide: https://ubuntu.com/wsl
- Snap Documentation: https://snapcraft.io/docs

---

**Previous**: [Architecture Overview](01-architecture.md)  
**Next**: [MicroK8s Installation](03-microk8s-installation.md)
