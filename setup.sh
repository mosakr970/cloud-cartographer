#!/bin/bash
set -e

# Configuration
MINIKUBE_CPUS=6
MINIKUBE_MEMORY=8192
MINIKUBE_DISK=40g
MINIKUBE_DRIVER=docker

# Logging helpers
header() { echo -e "\n==> $1"; }
info() { echo "  → $1"; }
log() { echo "  ✓ $1"; }
warn() { echo "  ! $1"; }
error() { echo "  ✗ $1"; exit 1; }

check_prerequisites() {
    header "Checking prerequisites"
    
    for cmd in minikube kubectl helm docker; do
        command -v "$cmd" &>/dev/null || error "Missing: $cmd"
    done
    
    log "All required tools found"
}

setup_minikube() {
    header "Setting up Minikube"

    if minikube status &>/dev/null; then
        warn "Minikube already running — deleting old cluster..."
        minikube delete
    fi

    info "Starting Minikube (${MINIKUBE_MEMORY}Mi memory, ${MINIKUBE_CPUS} CPUs)..."
    minikube start \
        --cpus="$MINIKUBE_CPUS" \
        --memory="$MINIKUBE_MEMORY" \
        --disk-size="$MINIKUBE_DISK" \
        --driver="$MINIKUBE_DRIVER" \
        --addons=ingress,metrics-server,default-storageclass,storage-provisioner

    info "Waiting for cluster to stabilize..."
    kubectl wait --for=condition=Ready nodes --all --timeout=120s
    
    log "Minikube started"
}

cleanup_existing() {
    header "Cleaning up existing deployments"
    
    local releases=(
        "backend-test:test" "frontend-test:test" "postgres-test:test"
        "backend-prod:prod" "frontend-prod:prod" "postgres-prod:prod"
        "prom-test:monitoring-test" "loki-test:monitoring-test" "pg-exporter-test:monitoring-test"
        "prom-prod:monitoring-prod" "loki-prod:monitoring-prod" "pg-exporter-prod:monitoring-prod"
        "argocd:argocd"
    )
    
    for entry in "${releases[@]}"; do
        IFS=':' read -r release ns <<< "$entry"
        helm uninstall "$release" -n "$ns" --wait 2>/dev/null && info "Removed $release" || true
    done
    
    log "Cleanup complete"
}

create_namespaces() {
    header "Creating namespaces"
    
    for ns in test prod monitoring-test monitoring-prod tools argocd; do
        kubectl create namespace "$ns" 2>/dev/null || info "$ns exists"
    done
    
    log "Namespaces ready"
}

build_images() {
    header "Building Docker images"
    
    eval $(minikube docker-env)
    
    info "Building backend..."
    docker build -q -t sample-backend:latest ./sample-app-main/backend/
    
    info "Building frontend..."
    docker build -q -t sample-frontend:latest ./sample-app-main/frontend/
    
    log "Images built"
}

setup_helm_repos() {
    header "Configuring Helm repositories"
    
    helm repo add bitnami https://charts.bitnami.com/bitnami 2>/dev/null || true
    helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>/dev/null || true
    helm repo add grafana https://grafana.github.io/helm-charts 2>/dev/null || true
    helm repo add argo https://argoproj.github.io/argo-helm 2>/dev/null || true
    helm repo update &>/dev/null
    
    log "Helm repos configured"
}

deploy_postgres() {
    header "Deploying PostgreSQL"
    
    info "Installing postgres-test..."
    helm install postgres-test bitnami/postgresql -n test \
        --set auth.postgresPassword=postgres \
        --set auth.username=postgres \
        --set auth.password=postgres \
        --set auth.database=postgres \
        --set primary.persistence.size=2Gi \
        --set primary.extendedConfiguration="max_connections=500
shared_buffers=512MB
effective_cache_size=1536MB
maintenance_work_mem=256MB
checkpoint_completion_target=0.9
wal_buffers=16MB
default_statistics_target=100
random_page_cost=1.1
effective_io_concurrency=200
work_mem=2MB
min_wal_size=1GB
max_wal_size=4GB" \
        --set primary.resources.requests.cpu=500m \
        --set primary.resources.requests.memory=2Gi \
        --set primary.resources.limits.cpu=4000m \
        --set primary.resources.limits.memory=4Gi \
        --wait --timeout 180s &>/dev/null
    
    info "Installing postgres-prod..."
    helm install postgres-prod bitnami/postgresql -n prod \
        --set auth.postgresPassword=postgres \
        --set auth.username=postgres \
        --set auth.password=postgres \
        --set auth.database=postgres \
        --set primary.persistence.size=5Gi \
        --set primary.extendedConfiguration="max_connections=500
shared_buffers=512MB
effective_cache_size=1536MB
maintenance_work_mem=256MB
checkpoint_completion_target=0.9
wal_buffers=16MB
default_statistics_target=100
random_page_cost=1.1
effective_io_concurrency=200
work_mem=2MB
min_wal_size=1GB
max_wal_size=4GB" \
        --set primary.resources.requests.cpu=500m \
        --set primary.resources.requests.memory=2Gi \
        --set primary.resources.limits.cpu=4000m \
        --set primary.resources.limits.memory=4Gi \
        --wait --timeout 180s &>/dev/null
    
    log "PostgreSQL deployed"
}

deploy_sample_app() {
    header "Deploying sample application"
    
    info "Test environment..."
    helm install backend-test ./helm-charts/backend/ -n test \
        --set replicaCount=2 \
        --set service.type=NodePort \
        --set env.POSTGRES_SERVER_HOST=postgres-test-postgresql.test.svc.cluster.local &>/dev/null
    helm install frontend-test ./helm-charts/frontend/ -n test \
        --set replicaCount=2 \
        --set backendUrl="http://backend-test-sample-backend.test.svc.cluster.local:8080" &>/dev/null
    
    info "Prod environment..."
    helm install backend-prod ./helm-charts/backend/ -n prod \
        --set env.POSTGRES_SERVER_HOST=postgres-prod-postgresql.prod.svc.cluster.local \
        --set replicaCount=2 \
        --set resources.requests.cpu=200m \
        --set resources.requests.memory=256Mi &>/dev/null
    helm install frontend-prod ./helm-charts/frontend/ -n prod \
        --set backendUrl="http://backend-prod-sample-backend.prod.svc.cluster.local:8080" \
        --set replicaCount=2 \
        --set resources.requests.cpu=100m \
        --set resources.requests.memory=128Mi &>/dev/null
    
    log "Sample app deployed"
}

deploy_monitoring() {
    header "Deploying monitoring stack"
    
    info "Test monitoring (Prometheus, Grafana, Loki)..."
    helm install prom-test prometheus-community/kube-prometheus-stack -n monitoring-test \
        --set prometheus.prometheusSpec.retention=30d \
        --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.resources.requests.storage=5Gi \
        --set grafana.adminPassword=admin123 \
        --set grafana.persistence.enabled=true \
        --set grafana.persistence.size=2Gi \
        --wait --timeout 300s &>/dev/null
    
    helm install loki-test grafana/loki-stack -n monitoring-test \
        --set loki.persistence.enabled=true \
        --set loki.persistence.size=5Gi \
        --set loki.config.limits_config.retention_period=8766h \
        --wait --timeout 180s &>/dev/null
    
    helm install pg-exporter-test prometheus-community/prometheus-postgres-exporter -n monitoring-test \
        --set config.datasource.host=postgres-test-postgresql.test.svc.cluster.local \
        --set config.datasource.user=postgres \
        --set config.datasource.password=postgres \
        --set config.datasource.database=postgres \
        --set config.datasource.sslmode=disable \
        --wait --timeout 120s &>/dev/null
    
    info "Prod monitoring (Prometheus, Grafana, Loki)..."
    helm install prom-prod prometheus-community/kube-prometheus-stack -n monitoring-prod \
        --set prometheus.prometheusSpec.retention=30d \
        --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.resources.requests.storage=10Gi \
        --set grafana.adminPassword=admin123 \
        --set grafana.persistence.enabled=true \
        --set grafana.persistence.size=2Gi \
        --wait --timeout 300s &>/dev/null
    
    helm install loki-prod grafana/loki-stack -n monitoring-prod \
        --set loki.persistence.enabled=true \
        --set loki.persistence.size=10Gi \
        --set loki.config.limits_config.retention_period=8766h \
        --wait --timeout 180s &>/dev/null
    
    helm install pg-exporter-prod prometheus-community/prometheus-postgres-exporter -n monitoring-prod \
        --set config.datasource.host=postgres-prod-postgresql.prod.svc.cluster.local \
        --set config.datasource.user=postgres \
        --set config.datasource.password=postgres \
        --set config.datasource.database=postgres \
        --set config.datasource.sslmode=disable \
        --wait --timeout 120s &>/dev/null
    
    log "Monitoring deployed"
}

deploy_argocd() {
    header "Deploying ArgoCD"
    
    helm install argocd argo/argo-cd -n argocd --wait --timeout 180s &>/dev/null
    ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d)
    
    log "ArgoCD deployed (password: $ARGOCD_PASSWORD)"
}

show_summary() {
    header "Deployment Complete"
    
    echo ""
    echo "Next steps:"
    echo "  1. Test backend (SSH tunnel for load testing):"
    echo "     NODEPORT=\$(kubectl get svc backend-test-sample-backend -n test -o jsonpath='{.spec.ports[0].nodePort}')"
    echo "     SSH_PORT=\$(docker ps --filter name=minikube --format \"{{.Ports}}\" | grep -oP '127.0.0.1:\K\d+(?=->22)' | head -1)"
    echo "     ssh -L 8080:localhost:\$NODEPORT docker@127.0.0.1 -p \$SSH_PORT -i \$(minikube ssh-key) -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -N &"
    echo "     sleep 3 && curl http://localhost:8080/api/ping  # Should return 'pong'"
    echo ""
    echo "  2. Grafana:      kubectl port-forward svc/prom-test-grafana -n monitoring-test 3001:80"
    echo "                   http://localhost:3001 (admin/admin123)"
    echo ""
    echo "  3. ArgoCD:       kubectl port-forward svc/argocd-server -n argocd 8081:443"
    echo "                   https://localhost:8081 (admin/$ARGOCD_PASSWORD)"
    echo ""
    echo "  4. Load test:    python3 -m venv .venv && .venv/bin/pip install locust"
    echo "                   .venv/bin/locust -f scripts/locustfile.py --host=http://localhost:8080 --headless -u 1000 -r 50 -t 10m"
    echo ""
}

# Main execution
main() {
    check_prerequisites
    setup_minikube
    cleanup_existing
    create_namespaces
    build_images
    setup_helm_repos
    deploy_postgres
    deploy_sample_app
    deploy_monitoring
    deploy_argocd
    show_summary
}

main
