#!/bin/bash
# Automated load testing script for Sample Application
# Usage: ./scripts/test.sh [users] [duration] [ramp_rate]
# Example: ./scripts/test.sh 1000 10m 50

set -e

# Default values
USERS=${1:-1000}
DURATION=${2:-10m}
RAMP_RATE=${3:-50}

# Validate arguments
if ! [[ "$USERS" =~ ^[0-9]+$ ]]; then
    echo "Error: Users must be a number"
    exit 1
fi

if ! [[ "$RAMP_RATE" =~ ^[0-9]+$ ]]; then
    echo "Error: Ramp rate must be a number"
    exit 1
fi

echo "Load test: $USERS users, $DURATION duration, $RAMP_RATE users/sec ramp"
echo ""

# Check prerequisites
command -v kubectl &>/dev/null || { echo "Error: kubectl not found"; exit 1; }
command -v docker &>/dev/null || { echo "Error: docker not found"; exit 1; }
command -v minikube &>/dev/null || { echo "Error: minikube not found"; exit 1; }
[ -d ".venv" ] || { echo "Error: Virtual environment not found"; exit 1; }
.venv/bin/python -c "import locust" 2>/dev/null || { echo "Error: Locust not installed"; exit 1; }

# Discover dynamic ports
NODEPORT=$(kubectl get svc backend-test-sample-backend -n test -o jsonpath='{.spec.ports[0].nodePort}' 2>/dev/null)
[ -z "$NODEPORT" ] && { echo "Error: Backend service not found"; exit 1; }

SSH_PORT=$(docker ps --filter name=minikube --format "{{.Ports}}" | grep -oP '127.0.0.1:\K\d+(?=->22)' | head -1)
[ -z "$SSH_PORT" ] && { echo "Error: Minikube SSH port not found"; exit 1; }

echo "Backend NodePort: $NODEPORT"
echo "Minikube SSH Port: $SSH_PORT"
echo ""

# Setup cleanup
cleanup() {
    [ ! -z "$SSH_PID" ] && kill $SSH_PID 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# Create SSH tunnel
echo "Setting up SSH tunnel..."
ssh -L 8080:localhost:$NODEPORT docker@127.0.0.1 -p $SSH_PORT \
  -i $(minikube ssh-key) \
  -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null \
  -N &

SSH_PID=$!
sleep 3

# Verify tunnel
curl -s http://localhost:8080/api/ping > /dev/null 2>&1 || {
    echo "Error: Backend not responding"
    exit 1
}

echo "SSH tunnel established (PID: $SSH_PID)"
echo ""

# Run Locust
echo "Starting load test..."
.venv/bin/locust -f scripts/locustfile.py \
  --host=http://localhost:8080 \
  --headless \
  -u $USERS \
  -r $RAMP_RATE \
  -t $DURATION

echo ""
echo "Load test complete"
