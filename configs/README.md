# Configuration Files

This directory contains example configuration files used in the documentation.

## Files

### Airflow
- `airflow-metrics-scrape.yaml`: ServiceMonitor for scraping Airflow StatsD metrics

### Grafana
- `grafana-sidecar-fix.yaml`: Fix for Grafana sidecar SSL certificate issues
- `alertmanager-datasource.yaml`: Alertmanager datasource for Grafana

### Prometheus
- Alert rules and custom configurations

## Usage

Apply configurations with kubectl:

```bash
kubectl apply -f <filename>
```

Or reference them in your GitOps repository (ArgoCD).
