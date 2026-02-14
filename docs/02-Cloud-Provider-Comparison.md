# Cloud Provider Comparison: AWS vs GCP

This document compares AWS and GCP as candidates for hosting our application infrastructure. All prices are monthly, in USD, and based on the Nordic regions listed below. Prices were pulled from official pricing pages in January 2026.

---

## Why These Two Providers?

We narrowed it down to AWS and GCP. Here's why:

- **AWS** has 32% market share, the most mature ecosystem, and the broadest service catalog. It's the safe pick.
- **GCP** created Kubernetes — which matters since our project is K8s-heavy. It also has a datacenter in Hamina, Finland (`europe-north1`), geographically close to us.
- **Azure** was excluded. No Nordic datacenter advantage, and its managed Kubernetes (AKS) isn't as polished as GKE.

This isn't a general "which cloud is better" comparison — it's specific to our project's needs: a Kubernetes-based web app with a Go backend, React frontend, and PostgreSQL database, deployed in the Nordics.

## Regions

| Provider | Region | Location |
|----------|--------|----------|
| AWS | `eu-north-1` | Stockholm, Sweden |
| GCP | `europe-north1` | Hamina, Finland |

Both are Nordic. GCP's Finland DC is slightly closer to our target users, but the difference is negligible in practice.

Latency between the two regions is minimal — both will serve Nordic users well. The choice comes down to pricing, services, and ecosystem fit rather than geographic performance.

---

## Service Mapping

This is the core comparison — what each provider calls things and what they cost.

### Kubernetes & Compute

| Component | AWS | GCP | Notes |
|-----------|-----|-----|-------|
| Managed K8s | EKS — $73/mo | GKE Standard — $73/mo | Same price |
| Small VM | EC2 t3.small — $15.77/mo | CE e2-small — $13.80/mo | GCP 12% cheaper |
| Medium VM | EC2 t3.medium — $31.54/mo | CE e2-medium — $27.59/mo | GCP 13% cheaper |

The control plane cost is identical. GCP's compute instances are consistently a bit cheaper in the Nordic regions. Both providers offer burstable and general-purpose instance families — we compared the closest equivalents in terms of vCPU and memory.

### Database

| Component | AWS | GCP | Notes |
|-----------|-----|-----|-------|
| PostgreSQL (HA) | RDS db.t4g.small Multi-AZ RI — ~$44/mo | Cloud SQL db-custom-2-3840 HA — ~$97/mo | AWS is 52% cheaper |

AWS wins big on databases. RDS has reserved instance pricing that Cloud SQL simply doesn't offer.

### Networking

| Component | AWS | GCP | Notes |
|-----------|-----|-----|-------|
| NAT Gateway | $32.85/mo each, need 1 per AZ (×3) | Cloud NAT — $20.21/mo, covers all zones | GCP way cheaper (1 vs 3) |
| Load Balancer | ALB — $16.43 base + LCU charges | Cloud LB — $20.44 flat | GCP more predictable |
| DNS | Route 53 — $0.50/zone | Cloud DNS — $0.20/zone | GCP cheaper |
| Static IP | Free when attached | $3.65/mo even when in use | AWS cheaper |

NAT is a big deal here. AWS needs one per availability zone (3 in `eu-north-1`), so you're looking at ~$99/mo vs GCP's ~$20/mo. That's a $79/mo difference from one service.

This was one of the biggest pricing surprises in our comparison. On a percentage basis, everything else is fairly close — but NAT alone tips the networking cost firmly toward GCP.

The ALB's "LCU charges" are worth calling out — they scale with traffic and can easily double the base cost. GCP's load balancer is a flat fee, which makes budgeting simpler.

### Storage

| Component | AWS | GCP | Notes |
|-----------|-----|-----|-------|
| Block Storage | EBS gp3 — $0.088/GB | SSD Persistent Disk — $0.187/GB | AWS 113% cheaper |
| Container Registry | ECR — $0.10/GB | Artifact Registry — $0.10/GB | Same |

AWS storage is significantly cheaper per GB. This matters more as data grows over time.

Note: both providers charge separately for IOPS and throughput beyond baseline, but for our expected storage volumes (under 100 GB) the base pricing above is what we'll actually pay.

### Security & Operations

| Component | AWS | GCP | Notes |
|-----------|-----|-----|-------|
| Monitoring | CloudWatch — paid | Cloud Monitoring — free (6-week retention) | GCP better free tier |
| Logging | CloudWatch Logs — $0.50/GB ingest | Cloud Logging — 50 GB/mo free (30-day retention) | GCP much better |
| Secrets | Secrets Manager $0.40/secret (or SSM free) | Secret Manager $0.06/secret | GCP cheaper |
| TLS Certs | ACM — free | Google-managed certs — free | Same |
| WAF | AWS WAF — $5/rule | Cloud Armor — $0.75/rule | GCP cheaper |
| IAM for K8s | IAM Roles for Service Accounts | Workload Identity | GCP more modern |

GCP's free monitoring and 50 GB/mo free logging are genuinely useful for a small project. On AWS, CloudWatch costs add up quietly.

For secrets management, AWS does offer SSM Parameter Store for free (basic tier), which is a reasonable alternative to the paid Secrets Manager. GCP's Secret Manager is cheap enough that the free alternative isn't necessary.

---

## Free Tier Comparison

| Feature | AWS | GCP |
|---------|-----|-----|
| Duration | 12 months (most services) | Always Free (many services) |
| Compute | 750 hr/mo t2.micro (12 months) | 1× e2-micro always free (US regions only) |
| Data Transfer | 100 GB/mo (12 months) | 1 TB/mo (always) |
| Monitoring | 10 custom metrics, 10 alarms | 150 metrics/resource, 50 GB logs |
| CI/CD | Nothing included | 120 min/day Cloud Build |
| New Account Credit | None | $300 for 90 days |

The big difference: AWS free tier mostly expires after 12 months. GCP's "Always Free" tier sticks around forever.

GCP's 1 TB/mo free egress is 10× what AWS offers — and it doesn't expire. For a project that stays small, this alone can save real money.

The $300 GCP credit is nice for initial testing but burns through fast if you're not careful.

Bottom line: if your project will be running for more than a year, GCP's always-free tier gives you a better baseline. AWS's free tier is more generous in the first year but drops off sharply after that.

---

## Pricing Models

### On-Demand

Both bill per-second, but with different minimums:

| | AWS | GCP |
|--|-----|-----|
| Billing granularity | Per-second (60s minimum) | Per-second (1s minimum) |
| Automatic discounts | None | 20–40% sustained use discounts (automatic) |

GCP automatically gives you discounts when a VM runs most of the month. You don't have to commit to anything — it just happens. This is particularly nice because you get savings without locking in — useful during early stages when you're still figuring out what instance sizes you actually need.

### Spot / Preemptible

Good for workloads that can handle interruptions (test environments, batch jobs):

| | AWS Spot | GCP Preemptible |
|--|----------|-----------------|
| Savings | Up to 70% off | Up to 91% off |
| Warning before termination | 2 minutes | 30 seconds |
| Max runtime | No limit | 24 hours |

GCP's discount is bigger, but the 24-hour max runtime and 30-second warning make it less practical for anything long-running. For our test/dev environments, either option works — but AWS Spot's longer runtime and warning window give more breathing room.

### Reserved / Committed Use

For production workloads you know will run continuously:

| | AWS | GCP |
|--|-----|-----|
| 1-year commitment | 30–40% off (Reserved Instances) | 37% off (Committed Use Discounts) |
| 3-year commitment | 50–60% off | 55% off |
| Flexibility | Instance-specific (or Savings Plans for more flex) | Resource-based — can mix machine types |

Similar discounts. GCP's committed use is more flexible since you commit to vCPUs and RAM, not a specific instance type. AWS Savings Plans offer similar flexibility but require more planning and management.

For this project, we probably won't use commitments in the first year — we need to understand actual usage patterns before locking in.

### Database Pricing

This is where AWS pulls ahead:

| | AWS RDS | GCP Cloud SQL |
|--|---------|---------------|
| Reserved pricing | Yes — 1yr 35% off, 3yr 50% off | No reserved pricing available |
| HA cost | Multi-AZ roughly doubles cost | HA roughly doubles cost |

For production databases that need high availability, AWS's reserved instances make a real difference. GCP Cloud SQL is always on-demand pricing. If the database is your biggest cost (and for many projects it is), this is a strong point in AWS's favor.

---

## Hidden & Supplementary Costs

These are the costs that don't show up in simple pricing comparisons but hit your bill every month.

### Data Transfer

| Cost | AWS | GCP |
|------|-----|-----|
| Cross-AZ/Zone transfer | $0.01/GB | $0.01/GB |
| NAT data processing | $0.045/GB | $0.045/GB |

Same on both. But if your services talk across zones a lot, this adds up.

In a typical 3-zone Kubernetes setup, cross-zone traffic is unavoidable — pods get scheduled wherever there's capacity. Expect at least a few GB/month of inter-zone transfer even for a small app.

### Things That Sneak Up On You

**ALB LCU charges (AWS):** The base cost of an ALB is $16.43/mo, but "Least Cost Unit" charges scale with connections, bandwidth, and rule evaluations. Under real traffic, the total can double.

**Elastic/Static IPs:** AWS elastic IPs are free while attached to a running instance. GCP static IPs cost $3.65/mo even when actively in use.

**Log costs (AWS):** CloudWatch Logs ingestion at $0.50/GB adds up fast. A logging bug that spews errors can cost real money before you notice. GCP gives you 50 GB/mo free, which is a nice buffer.

**Storage accumulation:** Logs (Loki generates ~10 GB/mo), database backups, container images — storage costs grow every month and are easy to forget about.

### Risk Scenarios

These aren't guaranteed costs, but they can spike your bill:

- **Test environment left running 24/7** — easy to forget, expensive to ignore
- **Log explosion from a bug** — one bad deploy can generate GB of logs per hour
- **DDoS traffic spike** — ingress is free but you still pay for NAT processing and compute

A practical tip: set up billing alerts on both providers. AWS has Budgets, GCP has Budget Alerts. Set a threshold at 80% and 100% of your expected monthly cost. This won't prevent overages, but it'll give you time to react.

---

## Recommendation

**GCP wins by a small margin (~1.6% cheaper overall).**

The main reasons to pick GCP for this project:

1. **Finland datacenter** — geographically closest to our users
2. **Simpler networking** — one Cloud NAT covers all zones ($20 vs $99/mo)
3. **1 TB free egress** — we won't pay for outbound data for a while
4. **GKE features** — auto-repair, auto-upgrade, built by the team that made Kubernetes
5. **Free monitoring and logging** — saves money and one less thing to configure

When AWS would be the better pick:

- You already have AWS infrastructure and don't want to manage two clouds
- You need mature RDS features with reserved instance pricing for databases
- You plan heavy use of spot instances in test/dev environments

The cost difference between the two is small enough that non-cost factors (team familiarity, datacenter location, Kubernetes-native tooling) should drive the decision. For our specific case, those factors all point to GCP.

---

## Pricing References

All prices in this document were sourced from or validated against these official pages. Cloud pricing changes regularly — always double-check before making commitments.

### AWS

| Service | URL |
|---------|-----|
| Pricing Calculator | https://calculator.aws.com |
| EC2 On-Demand | https://aws.amazon.com/ec2/pricing/on-demand/ |
| EKS | https://aws.amazon.com/eks/pricing/ |
| RDS PostgreSQL | https://aws.amazon.com/rds/postgresql/pricing/ |
| VPC / NAT Gateway | https://aws.amazon.com/vpc/pricing/ |
| EBS | https://aws.amazon.com/ebs/pricing/ |

### GCP

| Service | URL |
|---------|-----|
| Pricing Calculator | https://cloud.google.com/products/calculator |
| Compute Engine | https://cloud.google.com/compute/pricing |
| GKE | https://cloud.google.com/kubernetes-engine/pricing |
| Cloud SQL | https://cloud.google.com/sql/pricing |
| Cloud NAT | https://cloud.google.com/nat/pricing |
| Persistent Disk | https://cloud.google.com/compute/disks-image-pricing |
