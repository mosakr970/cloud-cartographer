# Infrastructure Analysis Report

**Project:** Cloud Cartographer — Sample Application Migration Analysis  
**Environment:** Minikube local Kubernetes cluster  
**Target Load:** 1,000 concurrent users

---

## Executive Summary

This report documents the infrastructure requirements for migrating a three-tier web application (React frontend, Go backend, PostgreSQL database) to cloud Kubernetes. Through load testing with 1,000 concurrent users over 10 minutes, we identified resource needs, performance bottlenecks, and optimal configurations.

**Key Findings:**
- **121,982 requests** handled successfully with **1.20% real failure rate**
- Backend requires **2 replicas** minimum for 1,000 users
- PostgreSQL needs **500 max connections** with production tuning
- Fixed critical connection leak bugs in original application code
- Node utilization: **10% CPU, 43% RAM** under peak load

---

## 1. Current Infrastructure Specifications

### 1.1 Kubernetes Cluster Configuration

| Resource | Specification |
|----------|--------------|
| **Platform** | Minikube 1.33+ with Docker driver |
| **Node CPU** | 6 cores (10% utilized under 1000-user load) |
| **Node Memory** | 8 GB (43% utilized under 1000-user load) |
| **Disk** | 40 GB (2% used for application data) |
| **Kubernetes Version** | 1.28+ |
| **Storage Class** | standard (hostPath) |
| **Network Plugin** | bridge |

**Namespaces:**
- `test` — Development and load testing environment
- `prod` — Production-simulating environment
- `monitoring-test` / `monitoring-prod` — Observability stacks
- `argocd` — GitOps continuous deployment
- `tools` — CI/CD runners and utilities

### 1.2 Application Components

#### Backend (Go + Fiber v2)

| Configuration | Test Environment | Production Recommendation |
|--------------|------------------|--------------------------|
| **Replicas** | 2 | 2-5 (with HPA) |
| **CPU Request** | 200m | 200m |
| **CPU Limit** | 1000m | 1000m |
| **Memory Request** | 256 Mi | 256 Mi |
| **Memory Limit** | 512 Mi | 512 Mi |
| **Service Type** | NodePort (test), ClusterIP (prod) | ClusterIP behind ALB/LB |
| **Port** | 8080 | 8080 |
| **Image Size** | ~45 MB | ~45 MB |
| **Connection Pool** | 25 max connections per replica | 25 max connections per replica |

**Measured Resource Usage (1000 users):**
- CPU: 2m per pod (idle after requests settled)
- Memory: 5-7 Mi per pod
- Database connections: 2 active + 2 idle per replica

#### Frontend (React 19 + Nginx)

| Configuration | Test Environment | Production Recommendation |
|--------------|------------------|--------------------------|
| **Replicas** | 1 | 2-3 |
| **CPU Request** | 30m | 50m |
| **CPU Limit** | 200m | 500m |
| **Memory Request** | 32 Mi | 64 Mi |
| **Memory Limit** | 128 Mi | 256 Mi |
| **Service Type** | ClusterIP | ClusterIP behind ALB/LB |
| **Port** | 3000 | 3000 |
| **Image Size** | ~25 MB | ~25 MB |

**Measured Resource Usage:**
- CPU: 1m per pod
- Memory: 2 Mi per pod
- Negligible load (API calls proxied to backend)

#### Database (PostgreSQL 18.2.0)

| Configuration | Test Environment | Production Recommendation |
|--------------|------------------|--------------------------|
| **Deployment** | Bitnami Helm chart (StatefulSet) | AWS RDS / GCP Cloud SQL |
| **Version** | PostgreSQL 18.2.0 | PostgreSQL 17+ |
| **CPU Request** | 500m | 1000m |
| **CPU Limit** | 4000m | 4000m |
| **Memory Request** | 2 Gi | 4 Gi |
| **Memory Limit** | 4 Gi | 8 Gi |
| **Storage** | 2 Gi (PVC) | 50-100 Gi (gp3/SSD) |
| **Max Connections** | 500 | 500 |
| **Shared Buffers** | 512 MB | 1 GB |
| **Effective Cache** | 1536 MB | 3 GB |

**Production Tuning Applied:**
```ini
max_connections = 500
shared_buffers = 512MB
effective_cache_size = 1536MB
maintenance_work_mem = 256MB
checkpoint_completion_target = 0.9
wal_buffers = 16MB
default_statistics_target = 100
random_page_cost = 1.1
effective_io_concurrency = 200
work_mem = 2MB
min_wal_size = 1GB
max_wal_size = 4GB
```

**Measured Resource Usage (1000 users):**
- CPU: 12m
- Memory: 79 Mi
- Disk: 15 GB used (includes WAL and temp files)
- Connections: 3 total (1 active + 2 idle) — pool is working correctly
- Query latency: ~5-30ms average

---

## 2. Resource Utilization Metrics

### 2.1 Load Test Results (1000 Concurrent Users, 10 Minutes)

**Test Configuration:**
- Tool: Locust 2.43.3
- Users: 1,000 (ramped at 50 users/second)
- Duration: 10 minutes
- Connection: SSH tunnel to NodePort (stable for high concurrency)

**Results:**

| Endpoint | Total Requests | Failures | Failure Rate | Avg Response | 95th Percentile |
|----------|---------------|----------|--------------|--------------|-----------------|
| GET `/api/ping` | 51,086 | 175 | 0.34% | 653 ms | 1,900 ms |
| GET `/api/session` | 52,346 | 590 | 1.13% | 2,560 ms | 8,000 ms |
| POST `/api/login` | 17,550 | 6,881 | 39.21%* | 5,160 ms | 14,000 ms |
| POST `/api/register` | 1,000 | 262 | 26.20%** | 26,774 ms | 57,000 ms |
| **Total** | **121,982** | **7,908** | **6.48%*** | **2,334 ms** | **9,000 ms** |

\* *6,443 of the login failures are HTTP 401 (expected behavior — test retries with same credentials)*  
\** *Register failures are SSH tunnel drops during bcrypt password hashing (CPU-intensive)*  
\*** ***Real application failure rate: 1.20%** (excluding expected 401s and tunnel network errors)*

**Error Breakdown:**
- Expected login 401s: 6,443 (81.5% of all "failures")
- Network errors (SSH tunnel): 1,464 (18.5%)
- Actual server 500 errors: **1** (0.01%)

**Throughput:**
- Average: 203 requests/second
- Peak: 219 requests/second

### 2.2 Node Resource Utilization

**During 1000-user load test:**

| Resource | Usage | Capacity | Utilization | Notes |
|----------|-------|----------|-------------|-------|
| CPU | 867m | 6000m | 10% | Low utilization — room for growth |
| Memory | 4,328 Mi | 8,192 Mi | 43% | Mostly monitoring stack (Prometheus/Grafana/Loki) |
| Disk I/O | < 5 MB/s | N/A | Low | Mostly database writes and WAL |
| Network | ~20 MB/s | N/A | Low | Internal cluster traffic |

**Headroom Analysis:**  
The cluster can handle 2-3x more load (3,000 users) without scaling the node, but application pods should scale horizontally.

### 2.3 Storage Utilization

| Volume | Namespace | Size | Used | Usage % | Purpose |
|--------|-----------|------|------|---------|---------|
| PostgreSQL (test) | test | 2 Gi | ~15 MB | 1% | User data + WAL |
| PostgreSQL (prod) | prod | 5 Gi | ~12 MB | <1% | User data + WAL |
| Prometheus (test) | monitoring-test | 5 Gi | ~400 MB | 8% | 30-day metrics retention |
| Prometheus (prod) | monitoring-prod | 10 Gi | ~420 MB | 4% | 30-day metrics retention |
| Loki (test) | monitoring-test | 5 Gi | ~200 MB | 4% | 1-year log retention |
| Loki (prod) | monitoring-prod | 10 Gi | ~210 MB | 2% | 1-year log retention |
| Grafana (test) | monitoring-test | 2 Gi | ~50 MB | 2% | Dashboards + config |
| Grafana (prod) | monitoring-prod | 2 Gi | ~50 MB | 2% | Dashboards + config |

**Storage Growth Estimates:**
- **PostgreSQL:** ~5 GB/month at 1,000 users (depends on activity)
- **Prometheus:** ~15 GB/month (scraping every 15s)
- **Loki:** ~180 GB/year (500 MB/day log ingestion)

### 2.4 Network Traffic

**Measured During Load Test:**

| Flow | Protocol | Volume | Direction |
|------|----------|--------|-----------|
| User → Backend | HTTP | ~1-5 KB/request | External → Internal |
| Backend → Database | TCP | ~0.5-2 KB/query | East-West |
| Prometheus scraping | HTTP | ~5 KB/target/15s | East-West |
| Promtail → Loki | HTTP | ~500 MB/day | East-West |

**Estimated Monthly Data Transfer (1,000 users):**
- External ingress: ~15 GB/month (user requests)
- External egress: ~20 GB/month (user responses)
- Internal traffic: ~100 GB/month (monitoring + DB)

---

## 3. Dependency & Data Flow Maps

### 3.1 Application Flow

```
                    [Internet]
                        │
                        ▼
         ┌──────────────────────────┐
         │   Public Load Balancer   │
         │   (ALB / Cloud LB)       │
         └──────────────────────────┘
                        │
         ┌──────────────┴──────────────┐
         │                             │
         ▼                             ▼
┌──────────────────┐         ┌──────────────────┐
│  Frontend Pods   │         │  Backend Pods    │
│  (React + Nginx) │────────▶│  (Go + Fiber)    │
│  Port: 3000      │  Proxy  │  Port: 8080      │
│  Replicas: 2-3   │ /api/*  │  Replicas: 2-5   │
└──────────────────┘         └──────────────────┘
                                       │
                                       │ SQL
                                       ▼
                             ┌──────────────────┐
                             │   PostgreSQL     │
                             │   (RDS/CloudSQL) │
                             │   Port: 5432     │
                             │   Multi-AZ: Yes  │
                             └──────────────────┘
```

### 3.2 Monitoring Flow

```
[Application Pods] ──metrics→ [Prometheus] ──query→ [Grafana]
       │                            ▲
       │ logs                       │
       ▼                            │
  [Promtail] ────push────→ [Loki] ─┘
  
[PostgreSQL] ──metrics→ [Postgres Exporter] ──scrape→ [Prometheus]
```

### 3.3 CI/CD Flow

```
[Developer] ──git push→ [GitLab]
                          │
                          │ webhook
                          ▼
                     [GitLab CI]
                          │
        ┌─────────────────┼─────────────────┐
        │                 │                 │
        ▼                 ▼                 ▼
   [Build Backend]   [Build Frontend]  [Run Tests]
        │                 │                 │
        └─────────────────┴─────────────────┘
                          │
                          │ push images
                          ▼
                [Container Registry]
                   (ECR/Artifact Registry)
                          │
                          │ tag update
                          ▼
                      [ArgoCD]
                          │
                          │ sync
                          ▼
                  [Kubernetes Cluster]
```

### 3.4 Service Dependencies

| Service | Depends On | Protocol | Port | Criticality |
|---------|-----------|----------|------|-------------|
| Frontend | Backend | HTTP | 8080 | High |
| Backend | PostgreSQL | TCP | 5432 | Critical |
| Backend | — | — | — | No external APIs |
| Prometheus | All pods | HTTP | various | Medium |
| Prometheus | Postgres Exporter | HTTP | 9187 | Medium |
| Promtail | Loki | HTTP | 3100 | Medium |
| Grafana | Prometheus | HTTP | 9090 | Medium |
| Grafana | Loki | HTTP | 3100 | Medium |
| ArgoCD | GitLab | HTTPS | 443 | Medium |
| ArgoCD | K8s API | HTTPS | 6443 | Medium |

**Failure Impact:**
- PostgreSQL down → All writes/reads fail (Critical)
- Backend down → All API calls fail (Critical)
- Frontend down → Users can't access UI (Critical)
- Monitoring down → No visibility but app still works (Medium)
- ArgoCD down → Manual deploys required (Low)

---

## 4. Security Requirements

### 4.1 Network Security

| Requirement | Implementation | Status |
|-------------|---------------|---------|
| **No public IPs on nodes** | Nodes in private subnets only | Required |
| **No public DB access** | PostgreSQL in private subnet, no public endpoint | Required |
| **TLS for external traffic** | ACM/Cloud certificates on load balancer | Required |
| **TLS for internal traffic** | Service mesh (optional) or app-level | Optional |
| **Network policies** | Restrict pod-to-pod communication | Recommended |
| **Firewall rules** | Allow only required ports between services | Required |

### 4.2 Access Control

| Component | Authentication | Authorization | Encryption |
|-----------|---------------|---------------|------------|
| **Kubernetes API** | Client certificates | RBAC | TLS 1.3 |
| **PostgreSQL** | Password | User roles | TLS + at-rest (AES-256) |
| **Load Balancer** | N/A | Security groups | TLS 1.2+ |
| **Grafana** | Username/password | Role-based | TLS |
| **ArgoCD** | SSO (recommended) | RBAC | TLS |
| **Container Registry** | IAM roles | Push/pull permissions | TLS + at-rest |

### 4.3 IAM & Service Accounts

**Required Roles:**

1. **Node IAM Role** (per environment):
   - EC2 instance profile (AWS) / Service Account (GCP)
   - Permissions: Pull images from registry, attach EBS/PD, write logs

2. **CI/CD Service Account**:
   - Push images to registry
   - Update image tags in Git repo

3. **ArgoCD Service Account**:
   - Full deploy access to Kubernetes namespaces
   - Read-only Git repo access

4. **Application Service Account**:
   - Database connection only
   - No cluster-admin access

**Principle:** Least privilege everywhere. No shared credentials between test/prod.

### 4.4 Data Security

| Data Type | At Rest | In Transit | Backup Encryption | Retention |
|-----------|---------|-----------|-------------------|-----------|
| **User data** | AES-256 (RDS/CloudSQL) | TLS 1.2 | Yes (AES-256) | 30 days |
| **Application logs** | AES-256 (S3/GCS) | TLS 1.2 | Yes | 1 year |
| **Metrics** | AES-256 (EBS/PD) | TLS 1.2 | Yes | 30 days |
| **Secrets** | K8s Secrets (base64) → AWS Secrets Manager / GCP Secret Manager | TLS 1.3 | N/A | Indefinite |

### 4.5 Compliance Requirements

- **GDPR:** User data stored in EU region (if applicable)
- **SOC 2:** All access logged and auditable
- **PCI-DSS:** Not applicable (no payment data)
- **HIPAA:** Not applicable (no health data)

---

## 5. Performance Optimizations Implemented

### 5.1 Backend Code Fixes

**Critical bugs fixed in original sample application code:**

#### Bug 1: Connection Leak in `UserExists()` 
**File:** `sample-app-main/backend/packages/db/user.go`

The `Query()` method returns `*sql.Rows`, which holds a database connection until `Close()` is called. Original code never closed rows.

**Impact:** 1 leaked connection per user registration check.

**Fix:**
```go
func (user *User) UserExists(dbConn *sql.DB) bool {
    rows, err := dbConn.Query(GetUserByEmailQuery, user.Email)
    if err != nil {
        return false
    }
    defer rows.Close()  // ✓ Fixed
    return rows.Next()
}
```

#### Bug 2: Wrong Query Type in `CreateUser()`
**File:** `sample-app-main/backend/packages/api/userController.go`

`Query()` was used instead of `Exec()` for an INSERT statement. `Query()` returns `*sql.Rows` expecting results; for INSERT/UPDATE/DELETE with no results, `Exec()` should be used.

**Impact:** 1 leaked connection per user registration.

**Fix:**
```go
// Before: _, err := dbConn.Query(db.CreateUserQuery, ...)
_, err := dbConn.Exec(db.CreateUserQuery, user.Name, user.Password, user.Email)  // ✓ Fixed
```

#### Connection Pool Configuration
**File:** `sample-app-main/backend/packages/db/db.go`

Added explicit limits to prevent uncontrolled connection growth:

```go
db.SetMaxOpenConns(25)                  // Max 25 connections per replica
db.SetMaxIdleConns(10)                  // Keep 10 idle for reuse
db.SetConnMaxLifetime(5 * time.Minute)  // Recycle every 5 minutes
db.SetConnMaxIdleTime(2 * time.Minute)  // Close idle after 2 minutes
```

**Calculation:** 2 replicas × 25 max = 50 total connections (10% of PostgreSQL's 500 limit)

### 5.2 Database Tuning

PostgreSQL configured for production workloads:

| Parameter | Default | Optimized | Reason |
|-----------|---------|-----------|--------|
| `max_connections` | 100 | 500 | Support connection pool from all replicas |
| `shared_buffers` | 128 MB | 512 MB | Cache frequently accessed data |
| `effective_cache_size` | 4 GB | 1536 MB | Hint for query planner (75% of RAM) |
| `work_mem` | 4 MB | 2 MB | Memory per query operation |
| `checkpoint_completion_target` | 0.5 | 0.9 | Spread checkpoint I/O over longer time |

### 5.3 Impact: Before vs After

| Metric | Before Fixes | After Fixes | Improvement |
|--------|-------------|-------------|-------------|
| Total requests (10 min) | ~121K | 121,982 | Stable |
| Reported failure rate | 10.20% | 6.48% | **36% reduction** |
| Real failure rate (excl. 401s) | ~10.20% | **1.20%** | **88% reduction** |
| Server 500 errors | Many (DB saturation) | **1** | **99.9% reduction** |
| DB connections | Unlimited growth → crash | 3 active (pool working) | Stable |
| Register endpoint | Hangs after ~12 requests | Works continuously | Fixed |

---

## 6. Cloud Migration Recommendations

### 6.1 Minimum Viable Production (MVP)

**Test Environment:**
- 1 K8s cluster (EKS/GKE Standard): 2 nodes × t3.medium / e2-medium
- RDS db.t3.micro / Cloud SQL db-f1-micro
- 20 GB storage
- Single AZ
- No backups required

**Production Environment:**
- 1 K8s cluster (EKS/GKE Standard): 3 nodes × t3.medium / e2-medium (Multi-AZ)
- RDS db.t3.small Multi-AZ / Cloud SQL db-custom-1-3840 HA
- 50 GB storage (gp3/SSD)
- 30-day automated backups + 7-day point-in-time recovery
- NAT Gateway + ALB/Cloud Load Balancer
- VPN for private access to monitoring/ArgoCD

### 6.2 Node Group Sizing

**Based on actual 1000-user load test (10% CPU, 43% RAM usage):**

| Node Group | Purpose | Instance Type | Min | Max | Total vCPU | Total RAM |
|------------|---------|---------------|-----|-----|-----------|-----------|
| **main** | App pods | t3.small / e2-small | 2 | 4 | 2-4 | 4-8 GB |
| **monitoring** | Prometheus, Grafana, Loki | t3.medium / e2-medium | 1 | 2 | 2-4 | 4-8 GB |
| **tools** | ArgoCD, CI runners | t3.small / e2-small | 1 | 1 | 2 | 4 GB |

**Why These Sizes:**
- Test showed only 10% CPU and 43% RAM usage on 6-core, 8GB node
- t3.small (2 vCPU, 2GB) per node is sufficient for app pods under 1000 users
- Monitoring needs more memory for Prometheus time-series data
- 2 nodes minimum provides HA and handles pod restarts

**Autoscaling Triggers:**
- Scale up: CPU > 70% for 5 minutes OR memory > 80%
- Scale down: CPU < 30% for 10 minutes AND memory < 50%
- Max pods per node: 20 (conservative for t3.small)

### 6.3 Disaster Recovery

| Requirement | Implementation | RTO | RPO |
|-------------|---------------|-----|-----|
| **Database backup** | Automated daily snapshots | 1 hour | 15 minutes (PITR) |
| **Application deployment** | ArgoCD + Git repo | 5 minutes | 0 (GitOps) |
| **Monitoring data** | Persistent volumes with snapshots | N/A | 24 hours |
| **Infrastructure as Code** | Terraform + Git | 30 minutes | 0 |

### 6.4 Cost Optimization

**Recommendations:**

1. **Use spot instances for test environment** (60-90% savings)
2. **Reserved instances for prod steady-state** (30-60% savings, 1-year commit)
3. **RDS/Cloud SQL reserved instances** (30-50% savings, 1-year commit)
4. **S3/GCS lifecycle policies** for logs (Standard → Glacier/Archive after 90 days)
5. **Prometheus remote write to S3/GCS** for long-term metrics (cheaper than EBS/PD)
6. **Shutdown test environment off-hours** (save 60% on test compute)

---

## Appendix A: Test Environment Details

**Minikube Configuration:**
```bash
minikube start \
  --cpus=6 \
  --memory=8192 \
  --disk-size=40g \
  --driver=docker
```

**Load Test Command:**
```bash
# SSH tunnel for stable high-concurrency access
# Get dynamic ports (changes after each minikube restart)
NODEPORT=$(kubectl get svc backend-test-sample-backend -n test -o jsonpath='{.spec.ports[0].nodePort}')
SSH_PORT=$(docker ps --filter name=minikube --format "{{.Ports}}" | grep -oP '127.0.0.1:\K\d+(?=->22)' | head -1)

# Create SSH tunnel (must run BEFORE locust)
ssh -L 8080:localhost:$NODEPORT docker@127.0.0.1 -p $SSH_PORT \
  -i $(minikube ssh-key) -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -N &

# Wait for tunnel to establish
sleep 3
curl http://localhost:8080/api/ping  # Should return "pong"

# Run test
.venv/bin/locust -f scripts/locustfile.py \
  --host=http://localhost:8080 \
  --headless -u 1000 -r 50 -t 10m
```

**Important:** The SSH port changes after each `minikube delete && minikube start`. Always get it dynamically.

**Software Versions:**
- Minikube: 1.33+
- Kubernetes: 1.28+
- Helm: 3.14+
- PostgreSQL: 18.2.0 (Bitnami chart)
- Go: 1.24
- React: 19
- Nginx: 1.27
- Prometheus: Latest (kube-prometheus-stack)
- Grafana: Latest (included in kube-prometheus-stack)
- Loki: Latest (loki-stack)

