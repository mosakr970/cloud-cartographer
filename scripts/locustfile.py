"""
Load testing script for the Sample Application.
Simulates realistic user behavior: register, login, check session, logout.

Recommended Usage (via wrapper script):
  # Install dependencies
  python3 -m venv .venv
  .venv/bin/pip install locust

  # Run automated tests (handles tunnel automatically)
  ./scripts/test.sh                # Default: 1000 users, 10m, ramp 50/sec
  ./scripts/test.sh 500            # 500 users, 10m
  ./scripts/test.sh 1000 15m       # 1000 users, 15 minutes
  ./scripts/test.sh 300 5m 30      # 300 users, 5 min, ramp 30/sec

Manual Usage (advanced):
  # Set up SSH tunnel manually
  NODEPORT=$(kubectl get svc backend-test-sample-backend -n test -o jsonpath='{.spec.ports[0].nodePort}')
  SSH_PORT=$(docker ps --filter name=minikube --format "{{.Ports}}" | grep -oP '127.0.0.1:\K\d+(?=->22)' | head -1)
  ssh -L 8080:localhost:$NODEPORT docker@127.0.0.1 -p $SSH_PORT -i $(minikube ssh-key) -N &

  # Run locust directly
  .venv/bin/locust -f scripts/locustfile.py --host=http://localhost:8080 --headless -u 1000 -r 50 -t 10m
"""
from locust import HttpUser, task, between
import random
import string


class SampleAppUser(HttpUser):
    """Simulates a user interacting with the sample app."""
    wait_time = between(1, 3)  # Wait 1-3 seconds between tasks

    def on_start(self):
        """Register and login when user starts."""
        self.email = f"user{''.join(random.choices(string.ascii_lowercase, k=8))}@test.com"
        self.password = "testpassword123"
        self.name = f"User {''.join(random.choices(string.ascii_uppercase, k=5))}"
        self.token = None

        # Register
        self.client.post("/api/register", json={
            "email": self.email,
            "password": self.password,
            "name": self.name,
        })

        # Login
        resp = self.client.post("/api/login", json={
            "email": self.email,
            "password": self.password,
        })
        if resp.status_code == 200:
            data = resp.json()
            self.token = data.get("token", "")

    @task(5)
    def check_session(self):
        """Most common action: check session (5x weight)."""
        if self.token:
            self.client.get("/api/session", headers={
                "Authorization": self.token,
            })

    @task(3)
    def ping(self):
        """Health check endpoint (3x weight)."""
        self.client.get("/api/ping")

    @task(1)
    def login(self):
        """Re-login (1x weight)."""
        resp = self.client.post("/api/login", json={
            "email": self.email,
            "password": self.password,
        })
        if resp.status_code == 200:
            data = resp.json()
            self.token = data.get("token", "")
