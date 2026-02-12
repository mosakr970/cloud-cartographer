"""
Load testing script for the Sample Application.
Simulates realistic user behavior: register, login, check session, logout.

Usage:
  pip install locust
  # Port-forward backend first:
  kubectl port-forward svc/backend-test-sample-backend -n test 8080:8080

  # Warm load (100 users)
  locust -f scripts/locustfile.py --host=http://localhost:8080 --headless -u 100 -r 10 -t 5m

  # Normal load (300 users)
  locust -f scripts/locustfile.py --host=http://localhost:8080 --headless -u 300 -r 30 -t 10m

  # Peak load (1000 users)
  locust -f scripts/locustfile.py --host=http://localhost:8080 --headless -u 1000 -r 50 -t 15m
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
