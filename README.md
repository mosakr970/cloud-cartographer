# Cloud Cartographer

Cloud cost analysis and migration planning for a sample application (Go/Fiber + React + PostgreSQL) from local Kubernetes (Minikube) to AWS/GCP.

## Project Structure

```
├── docs/                    # Deliverable documentation
│   ├── 01-infrastructure-analysis-report.md
│   ├── 02-Cloud-Provider-Comparison.md
│   ├── 03-Migration-Cost-Analysis.md
│   ├── 04-Risk-Assessment-Management-Plan.md
│   └── data
│       ├── Estimate-aws.csv
│       ├── Estimate-google-production.csv
│       └── Estimate-google-test.csv
├── helm-charts             # Helm charts for sample app
│   ├── backend
│   └── frontend
├── sample-app-main         # Given sample application
│   ├── backend             # Go 1.24 + Fiber v2
│   └── frontend            # React 19 + Nginx
├── scripts                 # Load testing (Locust)
│   ├── locustfile.py
│   └── test.sh
├── README.md
├── Review-Answers.md
└── setup.sh
```

## Approach

- **Local:** Minikube + Helm charts (production-like layout)
- **Monitoring:** kube-prometheus-stack, loki-stack (community charts)
- **Database:** bitnami/postgresql (Helm chart)
- **GitOps:** ArgoCD
- **Cloud targets:** AWS (EKS) vs GCP (GKE Standard)

## Quick Start

### Prerequisites

Before running the setup script, ensure you have:
- Minikube installed and running
- kubectl installed
- Helm 3 installed
- Docker installed

### Automated Setup

**Run the automated setup script:**
```bash
./setup.sh
```

This script will:
- Check for prerequisites
- Clean up any existing deployments
- Create namespaces (test, prod, monitoring-test, monitoring-prod, tools, argocd)
- Build Docker images in Minikube
- Deploy PostgreSQL (test + prod)
- Deploy sample application (test + prod)
- Deploy monitoring stack (Prometheus, Grafana, Loki, Promtail, postgres-exporter)
- Deploy ArgoCD
- Provide next steps and access instructions

### Load Testing

**Run automated load tests with the wrapper script:**
```bash
# Default: 1000 users, 10 minutes, ramp 50/sec
./scripts/test.sh

# Custom parameters: [users] [duration] [ramp_rate]
./scripts/test.sh 500           # 500 users
./scripts/test.sh 1000 15m      # 1000 users, 15 minutes
./scripts/test.sh 300 5m 30     # 300 users, 5 min, ramp 30/sec
```

The script automatically:
- Discovers dynamic ports (NodePort, SSH port)
- Sets up SSH tunnel to Minikube
- Runs Locust load test
- Cleans up tunnel on exit

**Requirements:**
```bash
python3 -m venv .venv
.venv/bin/pip install locust
```
