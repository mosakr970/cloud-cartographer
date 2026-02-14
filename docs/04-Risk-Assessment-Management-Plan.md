# Risk Assessment & Management Plan

## What This Document Covers

This is the plan for keeping costs under control, resources optimized, and risks managed after migrating to the cloud. The goal is simple: don't waste money, don't lose data, and don't get surprised by anything.

---

## 1. Cost Management Controls

### Budget Setup

We're working with two environments and a combined monthly budget of **$520**:

| Environment | Monthly Budget | What It Covers |
|-------------|---------------|----------------|
| Test | $200 | Development, testing, QA workloads |
| Production | $320 | Live application serving real users |

Both AWS and GCP offer free budget alerting tools — AWS Budgets (free for up to 2 budgets) and GCP Cloud Billing budgets. We'll set up alerts at four thresholds:

- **50%** — Just a heads-up, things are on track or slightly ahead
- **75%** — Time to review what's consuming the most
- **90%** — Trigger automatic action: stop spot/preemptible instances in test
- **100%** — Freeze all non-critical scaling, no new resources until reviewed

Notifications go to a shared Slack channel and email via SNS (AWS) or Pub/Sub (GCP). The idea is that nobody should ever be surprised by a bill.

### Cost Anomaly Detection

Both providers have built-in anomaly detection that we'll turn on:

- **AWS Cost Anomaly Detection** monitors individual services and flags anything that deviates from the norm. We set it to alert on anomalies over **$10**.
- **GCP Recommender Cost Insights** does similar analysis. We'll also export billing data to BigQuery so we can run custom queries if something looks off.

**When an anomaly is detected, the response is:**

1. Slack alert fires within **5 minutes**
2. Someone investigates within **30 minutes**
3. Issue is mitigated within **2 hours**

Most anomalies will be innocent (a test that ran longer than expected, a forgotten resource). But catching them fast means they stay cheap.

---

## 2. Resource Optimization Strategy

### Right-Sizing

From our load testing at 1,000 concurrent users, we measured **10% CPU** and **43% RAM** utilization. That tells us the current instance types (t3.small on AWS, e2-small on GCP) are appropriately sized — no need to go bigger.

The real savings come from *how* we pay for those instances:

| Strategy | Where | Savings | How It Works |
|----------|-------|---------|-------------|
| Spot / Preemptible instances | Test environment | 62–70% | Can be interrupted, but test doesn't need 100% uptime |
| 1-year Reserved / Committed Use | Production | ~37% | Commit to running prod for a year at a discount |

**Review cadence:** Weekly during the first month to make sure sizing holds up under real traffic, then monthly, and quarterly when it's time to decide whether to renew or adjust commitments.

### Storage Lifecycle

Logs and backups pile up fast. Here's how we keep storage costs sane:

| Data Type | Test Retention | Prod Retention | After Retention |
|-----------|---------------|----------------|-----------------|
| Loki logs | 30 days | 1 year | Move to cold storage (S3 Glacier / GCS Coldline) after 30 days |
| Prometheus metrics | 15 days | 30 days | Deleted |
| Database backups | 7 days | 30 days | Deleted |
| EBS/PD snapshots | Daily, keep 7 days | Daily, keep 7 days | Deleted |

This saves roughly **$19–24/month** compared to keeping everything in hot storage forever.

### Auto-Shutdown for Test Environment

The test environment doesn't need to run 24/7. We'll schedule it to be active only **Monday–Friday, 7 AM – 8 PM** (Finland time).

The math:
- Active hours per month: ~281
- Total hours per month: 730
- **Savings: ~61%, or about $100–118/month**

On AWS, this is done with a Lambda function triggered by EventBridge on a cron schedule. On GCP, it's Cloud Scheduler calling a Cloud Function. Both just start/stop the test cluster nodes on schedule.

### Reserved/Committed Use Reviews

Every quarter, we check whether our commitments still make sense:

- **Utilization above 90%?** Consider upgrading to a 3-year commitment for deeper discounts (50–60% on AWS, up to 55% on GCP).
- **Utilization below 70%?** Don't renew — switch back to on-demand and right-size first.

---

## 3. Risk Mitigation

### Financial Risks

| Risk | What Could Happen | Worst Case Cost Impact | Mitigation |
|------|-------------------|----------------------|------------|
| **Traffic spike** (DDoS or going viral) | Autoscaler spins up resources uncontrollably | +$645/mo (123% over budget) | WAF rate limiting (2,000 req/5min per IP), CDN caching for static assets, HPA capped at max 10 replicas, billing alarms trigger at 90% |
| **Resource sprawl** | Orphaned load balancers, forgotten test instances, unused disks | +$50–200/mo wasted | Mandatory tagging on all resources, auto-expiry tags on test resources, weekly cleanup of untagged/unused resources, use Trusted Advisor (AWS) and Recommender (GCP) |

### Operational Risks

| Risk | What Could Happen | Recovery Plan | Recovery Time |
|------|-------------------|--------------|---------------|
| **Database failure** | Primary database instance goes down | Production uses Multi-AZ (AWS) or Regional HA (GCP) with automatic failover. Daily backups plus point-in-time recovery. | **RTO: 2 min, RPO: 5 min.** Auto-failover takes 60–120s on AWS, under 60s on GCP. |
| **Data loss** (accidental deletion, bad migration) | Someone drops a table or corrupts data | Use point-in-time recovery to restore to 5 minutes before the incident. IAM policies restrict who can modify prod databases. DDL statements are monitored. | Restore takes minutes depending on database size. |
| **Kubernetes control plane outage** | Can't deploy or scale, but existing pods keep running | EKS and GKE are managed services with 99.95% SLA. Workloads run across 3 availability zones, so even if one zone goes down, the app stays up. | Wait for provider to restore (usually minutes). Pods already running are unaffected. |

### Security Risks

| Risk | What Could Happen | Mitigation |
|------|-------------------|------------|
| **Credential compromise** | Attacker gets access to cloud accounts | MFA required on every account, no exceptions. Least-privilege IAM roles. Short-lived tokens instead of long-lived keys. Workload Identity for pod-to-cloud-service auth. Service quotas cap instances at 20 to limit blast radius. GuardDuty (AWS) / Security Command Center (GCP) for threat detection. |
| **DDoS attack** | App becomes unavailable, costs spike from traffic | AWS Shield Standard (free) and GCP Cloud Armor for L3/L4 protection. WAF rules limit requests to 2,000 per 5 minutes per IP. CDN caches static assets so origin servers aren't hit directly. |

### Risk Matrix Summary

| Risk | Likelihood | Impact | After Mitigation |
|------|-----------|--------|-----------------|
| Budget overrun (traffic spike) | Medium | High | **Low** |
| Resource sprawl | Medium | Medium | **Low** |
| Database failure | Low | Critical | **Very Low** |
| Data loss | Low | Critical | **Very Low** |
| Kubernetes control plane outage | Very Low | High | **Very Low** |
| Credential compromise | Medium | Critical | **Low** |
| DDoS attack | Low | Medium | **Medium** |

The only risk that stays at "Medium" after mitigation is DDoS — because you can't fully prevent it, only absorb and deflect it. Everything else drops to Low or Very Low with the controls in place.

---

## 4. Resource Tagging Strategy

Tags are how we track what belongs to whom, what it costs, and whether it should still exist. Every single cloud resource gets these mandatory tags:

| Tag | Example Value | Why We Need It |
|-----|--------------|----------------|
| Environment | `test` / `production` | Split costs by environment |
| Project | `cloud-cartographer` | Track costs per project |
| Owner | `devops-team` | Know who's responsible |
| CostCenter | `engineering` | Finance reporting |
| Terraform | `true` / `false` | Know if it's managed by IaC |
| CreatedDate | `2026-02-13` | Audit trail, find old resources |

**Optional but useful tags:** ExpiryDate (auto-cleanup candidates), Backup (backup policy), Compliance (regulatory scope), Application (which app component).

### Enforcement

Tags aren't optional — we enforce them at the organization level:

- **AWS:** Service Control Policies block resource creation if required tags are missing.
- **GCP:** Organization Policies enforce required labels on all new resources.
- **Terraform:** The provider block includes default tags so common tags are applied automatically. Any resource missing tags will fail the Terraform plan.

If a resource somehow gets created without tags, the weekly cleanup process flags it for review.

---

## 5. Review Schedule

| Frequency | What We Do |
|-----------|-----------|
| **Daily** | Quick glance at the cost dashboard — are we trending on budget? |
| **Weekly** | Review any cost anomaly alerts. Clean up orphaned/untagged resources. |
| **Monthly** | Compare actual spend vs. budget. Run a tag compliance audit. |
| **Quarterly** | Deep cost analysis across all services. Test disaster recovery (database failover drill). Review reserved/committed use — renew, upgrade, or drop. |
| **Annually** | Full risk reassessment. Compare current provider pricing — is our setup still the best deal? |

---

## Summary

The core philosophy is straightforward: **set budgets with automated alerts, optimize resources so we're not paying for idle capacity, and have clear plans for when things go wrong.** The test environment auto-shuts down on nights and weekends (saving ~$100/mo), production runs on reserved instances (saving ~37%), and every resource is tagged so nothing gets lost or forgotten. If a risk materializes, we know the recovery time and who's responsible.

Total expected monthly savings from optimization: **~$150–180/month** across storage lifecycle policies, test auto-shutdown, and commitment discounts.
