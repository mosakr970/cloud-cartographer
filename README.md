# Cloud Cartographer

Cloud cost analysis and migration planning for a sample application (Go/Fiber + React + PostgreSQL) from local Kubernetes (Minikube) to AWS/GCP.

## Project Structure

```
├── docs/                    # Deliverable documentation
│   ├── 00-scope.md
│   ├── 01-performance-baseline.md
│   ├── 02-dependency-map.md
│   ├── 03-cloud-architecture.md
│   ├── 04-cost-analysis.md
│   ├── 05-pricing-models.md
│   └── 06-final-recommendation.md
├── diagrams/                # Architecture diagrams (Excalidraw)
├── helm-charts/             # Helm charts for sample app
│   ├── backend/
│   └── frontend/
├── sample-app-main/         # Given sample application
│   ├── backend/             # Go 1.24 + Fiber v2
│   └── frontend/            # React 19 + Nginx
├── scripts/                 # Load testing (Locust)
├── PROJECT.md               # Project requirements
└── ROADMAP.md               # Full detailed roadmap
```

## Approach

- **Local:** Minikube + Helm charts (production-like layout)
- **Monitoring:** kube-prometheus-stack, loki-stack (community charts)
- **Database:** bitnami/postgresql (Helm chart)
- **GitOps:** ArgoCD
- **Cloud targets:** AWS (EKS) vs GCP (GKE Standard)

## Quick Start

See [ROADMAP.md](ROADMAP.md) for the full step-by-step guide starting from Phase 0.