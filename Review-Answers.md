# Review Answers

Quick answers to each review question, written the way I'd explain it in person. Each answer references the relevant doc if you want more detail.

---

## Mandatory Questions

### Q1: Infrastructure Analysis Report exists

Yes. See [01-Infrastructure Analysis Report](docs/01-infrastructure-analysis-report.md). It covers the full local setup, load testing results, resource utilization, dependency maps, security requirements, bug fixes, and cloud migration sizing.

### Q2: Cloud Provider Comparison Document exists

Yes. See [02-Cloud Provider Comparison](docs/02-Cloud-Provider-Comparison.md). It compares AWS and GCP across services, free tiers, pricing models, and hidden costs for our specific project.

### Q3: Migration Cost Analysis exists

Yes. See [03-Migration Cost Analysis](docs/03-Migration-Cost-Analysis.md). Full cost breakdown for both providers, both environments, with pricing from official calculators.

### Q4: Risk Assessment & Management Plan exists

Yes. See [04-Risk Assessment & Management Plan](docs/04-Risk-Assessment-Management-Plan.md). Covers budget alerts, resource optimization, risk mitigation, and tagging strategy.

---

### Q5: Key differences between cloud deployment models (IaaS, PaaS, SaaS)

- **IaaS (Infrastructure as a Service):** You rent the raw building blocks — virtual machines, storage, networking. You manage everything on top: OS, apps, updates. Examples: EC2, Compute Engine. This is mostly what we use in this project — we control the Kubernetes nodes, install our own monitoring stack, configure networking, etc.

- **PaaS (Platform as a Service):** The provider handles the infrastructure and you just deploy your code. You don't manage servers or OS updates. Examples: AWS Elastic Beanstalk, Google App Engine, managed databases (RDS, Cloud SQL). Our databases are PaaS — we don't manage the DB server OS, just the database itself.

- **SaaS (Software as a Service):** Fully managed software you just use. Examples: Gmail, Slack, GitHub. GitLab SaaS would be SaaS. We're not really using SaaS in the infrastructure layer.

For this project, **IaaS** is the primary model (EKS/GKE nodes, VPCs, NAT gateways), with some **PaaS** elements (RDS/Cloud SQL for the database). We use IaaS because we need fine control over the Kubernetes cluster — things like node group sizing, network policies, and self-hosted monitoring. Managed Kubernetes (EKS/GKE) sits between IaaS and PaaS: the control plane is managed, but we still control the nodes.

### Q6: CapEx vs OpEx in cloud computing

- **CapEx (Capital Expenditure):** Buying physical hardware upfront. You own it, it depreciates over time. Example: buying 10 servers for your data center.

- **OpEx (Operational Expenditure):** Paying as you go, like a subscription. No upfront costs, but ongoing monthly bills. Example: cloud computing — you pay monthly for VMs, databases, etc.

Cloud is OpEx. Instead of buying servers for $50,000 upfront, we pay ~$500/month. The benefit is flexibility — we can scale up when traffic grows and scale down when it doesn't. The risk is that monthly costs accumulate if you don't manage them, which is why the risk assessment doc focuses heavily on budget alerts and optimization.

For this project, the OpEx model means we can start small (a few hundred dollars/month) and grow only when needed. If this were on-premises, we'd need to buy hardware sized for peak load upfront — which would be way more expensive and mostly idle.

### Q7: Security challenges in cloud migration vs on-premises

The main security challenges when moving to the cloud:

1. **Shared responsibility model:** On-prem, you control everything. In the cloud, you share responsibility with the provider. They secure the physical infrastructure, you secure your configurations. Misconfigured security groups or public S3 buckets are the #1 cause of cloud breaches — and those are on you, not the provider.

2. **Network exposure:** On-prem, your servers sit behind a corporate firewall. In the cloud, everything is potentially internet-accessible. You need explicit rules to keep things private — private subnets, no public IPs on nodes or databases, security groups/firewalls, NAT gateways for outbound traffic.

3. **Identity and access management:** More people and services need access to cloud APIs. Credential leaks (e.g., accidentally pushing AWS keys to GitHub) are a real threat. We mitigate this with MFA, short-lived tokens, Workload Identity, and service quotas.

4. **Data in transit:** Traffic between services goes over the provider's network, not a private LAN. TLS everywhere is mandatory.

5. **Multi-tenancy:** Your workloads run on shared physical hardware. While providers isolate tenants well, it's a different trust model than owning your own hardware.

Our security requirements (see doc 01) cover all of these: private subnets only, TLS on all external traffic, RBAC, encryption at rest, and Secrets Manager instead of plain Kubernetes secrets.

### Q8: Resource utilization metrics include peak and average CPU & RAM

Yes. From our load test with 1,000 concurrent users:

- **CPU:** 867m out of 6000m = **10% utilization**
- **Memory:** 4,328 Mi out of 8,192 Mi = **43% utilization**
- **Disk I/O:** < 5 MB/s (low)
- **Network:** ~20 MB/s (low)

These are measured during peak load (all 1,000 users active simultaneously). The cluster has headroom for 2-3x more traffic. Full details in doc 01, "Resource Utilization" section.

### Q9: Network traffic volumes documented

Yes. From the load test:

- **User → Backend:** 1-5 KB per request
- **Backend → Database:** 0.5-2 KB per query
- **Prometheus scraping:** ~5 KB per target per 15 seconds
- **Promtail → Loki:** ~500 MB/day

Monthly estimates: ~15 GB ingress, ~20 GB egress, ~100 GB internal. These numbers fed directly into the cost estimates for data transfer and NAT gateway sizing. See doc 01, "Network Traffic" section.

### Q10: Approach to metric collection

We used **Locust** (a Python-based load testing tool) to simulate 1,000 concurrent users hitting the backend API for 10 minutes. The test ramped up at 50 users/second until reaching 1,000.

For infrastructure metrics, **Prometheus** scraped all pods every 15 seconds. We checked `kubectl top nodes` and `kubectl top pods` during the test to get real-time CPU/RAM numbers. Prometheus Postgres Exporter gave us database-specific metrics (connections, query latency).

For storage, we checked PersistentVolumeClaim usage with `kubectl get pvc` and `df` inside pods.

The key was running the load test at full capacity to see peak behavior — idle metrics don't tell you much. We specifically went after the 1,000-user scenario because that's the production target.

### Q11: Dependency map shows all service connections

Yes. Doc 01 has three diagrams:

1. **Application Flow:** Internet → Load Balancer → Frontend/Backend Pods → PostgreSQL
2. **Monitoring Flow:** App Pods → Prometheus/Promtail → Grafana/Loki, PostgreSQL → Postgres Exporter → Prometheus
3. **CI/CD Flow:** Developer → GitLab → GitLab CI → Container Registry → ArgoCD → K8s Cluster

Plus a service dependency table showing what depends on what and how critical each connection is (e.g., Backend → PostgreSQL = Critical, Monitoring → Pods = Medium).

### Q12: Network traffic for CI/CD and deployments

CI/CD traffic is mostly within the cluster. ArgoCD pulls from GitLab over HTTPS (port 443), image pulls from the container registry are typically a few hundred MB per deployment. Build artifacts go through GitLab CI runners that run inside the cluster.

This traffic is internal to the cluster (east-west), so it doesn't hit NAT gateways or incur external egress costs — except for the initial image pull from the registry, which goes through NAT if the registry is external.

In our monitoring flow diagram, ArgoCD depends on GitLab (HTTPS/443) and the K8s API (HTTPS/6443). Traffic volumes for deployments are minimal compared to user traffic.

### Q13: Report documents required cloud security mechanisms

Yes. Doc 01 has a security requirements table covering:

- No public IPs on nodes or databases
- TLS for all external traffic via managed certificates
- Network policies to restrict pod-to-pod communication
- RBAC for Kubernetes API access
- Encryption at rest (AES-256) for all storage
- Secrets management via cloud provider (Secrets Manager / Secret Manager)
- GDPR compliance (data stays in EU)
- Separate credentials for test and production
- Least privilege IAM roles (4 roles defined: node, CI/CD, ArgoCD, app)

### Q14: Explain different cloud security mechanisms

The main security mechanisms we use:

- **IAM (Identity and Access Management):** Controls who can do what. Every service and person gets a role with the minimum permissions they need. For example, the app service account can only access the database — it can't create new VMs or delete backups.

- **Network security (Security Groups / Firewall Rules):** Controls what traffic can flow where. Nodes sit in private subnets with no public IPs. Only the load balancer is publicly accessible. The database is in a private subnet with no internet access.

- **Encryption:** Data at rest is encrypted with AES-256 (RDS/Cloud SQL handles this automatically). Data in transit uses TLS (managed certificates on the load balancer, TLS for internal DB connections).

- **Secrets Management:** Cloud-native secrets managers (AWS Secrets Manager, GCP Secret Manager) instead of storing passwords in plain Kubernetes secrets or environment variables.

- **Workload Identity / IRSA:** Instead of giving pods static cloud credentials (dangerous), we use the provider's identity federation — pods assume IAM roles based on their Kubernetes service account. No long-lived keys to leak.

- **DDoS Protection:** AWS Shield Standard (free, always on) and GCP Cloud Armor protect against volumetric attacks at the network level.

### Q15: Detailed specs for all servers

Yes. Doc 01 lists specs for every component:

- **Backend:** 2 replicas, 200m/500m CPU, 256Mi/512Mi RAM, port 8080
- **Frontend:** 2 replicas, 30m/100m CPU, 64Mi/128Mi RAM, port 3000
- **PostgreSQL:** 1 replica, 250m/1000m CPU, 256Mi/1Gi RAM, max_connections=500
- **Prometheus:** kube-prometheus-stack, 15s scrape, 30-day retention
- **Loki + Promtail:** loki-stack, 1-year retention
- **Grafana:** via kube-prometheus-stack

For cloud sizing, the recommended node groups are: main (t3.small/e2-small, 2-4 nodes), monitoring (t3.medium/e2-medium, 1-2 nodes), tools (t3.small/e2-small, 1 node).

### Q16: Kubernetes infrastructure requirements documented

Yes. Doc 01 covers:

- **Runtime:** EKS (AWS) / GKE Standard (GCP) — Autopilot mode is not used
- **Node groups:** 3 groups (main, monitoring, tools) with horizontal autoscaling
- **Multi-AZ:** Production spans 3 availability zones for HA
- **Networking:** Private subnets, NAT gateway for outbound, load balancer for inbound
- **Storage:** gp3/SSD PersistentVolumes for Prometheus, Loki, Grafana, PostgreSQL
- **Autoscaling:** Scale up at 70% CPU or 80% RAM, scale down at 30% CPU and 50% RAM

### Q17: Infrastructure sizing decisions and scaling requirements

We sized based on actual load test measurements. At 1,000 users, the app used 10% CPU and 43% RAM on a 6-core/8GB node. So for cloud:

- **t3.small / e2-small** (2 vCPU, 2 GB) is enough for app pods since they only need a fraction of one core
- **t3.medium / e2-medium** (2 vCPU, 4 GB) for monitoring because Prometheus needs more memory for time-series data
- Minimum 2 main nodes for production HA

For scaling: the cluster can handle up to 3,000 users before needing more nodes (based on 10% CPU utilization). Beyond that, horizontal pod autoscaling kicks in first, then cluster autoscaling adds nodes. The HPA is capped at 10 replicas to prevent runaway costs.

### Q18: Compare 2 out of 3 major providers

Yes. We compared **AWS** and **GCP**. The full comparison is in doc 02.

### Q19: Reasoning for choosing those 2 providers

- **AWS:** 32% market share, largest ecosystem, most mature services. It's the default safe choice for enterprise workloads.
- **GCP:** Created Kubernetes, which is the core of our infrastructure. Has a datacenter in Hamina, Finland (geographically close to us). GKE is generally considered the best managed Kubernetes offering.
- **Azure was excluded:** No Nordic datacenter advantage for our use case, and AKS is less polished than GKE for Kubernetes-native workflows.

Since this project is heavily Kubernetes-based and targets Nordic users, AWS + GCP was the natural pair.

### Q20: Each component mapped to equivalent services

Yes. Doc 02 has a full service mapping table covering Kubernetes, compute, databases, networking, storage, and security/operations. Every infrastructure component has a named equivalent on both AWS and GCP with pricing. See the "Service Mapping" section.

### Q21: Network services include load balancing

Yes. Doc 02 covers:

- **Load Balancing:** AWS ALB ($16.43 base + LCU charges) vs GCP Cloud LB ($20.44 flat fee)
- **NAT Gateway:** AWS NAT ($32.85/mo each, 1 per AZ) vs GCP Cloud NAT ($20.21/mo, covers all zones)
- **DNS:** Route 53 ($0.50/zone) vs Cloud DNS ($0.20/zone)
- **Static IPs:** AWS free when attached, GCP $3.65/mo even in use

### Q22: Free tier limitations and duration

Yes. Doc 02 has a complete free tier comparison table:

- **AWS:** Mostly 12-month free tier (t2.micro, 100 GB egress, RDS micro). Expires after year 1.
- **GCP:** Many "Always Free" services (1 TB egress, 50 GB logging, 120 min/day Cloud Build, $300 new account credit for 90 days).

The key difference: GCP's free tier is permanent for many services, AWS's mostly expires.

### Q23: Components that can operate within free tier

- **Data transfer (GCP):** At 30 GB/month production egress, GCP's 1 TB free tier covers us easily — forever.
- **Monitoring (GCP):** Cloud Monitoring and 50 GB/month Cloud Logging are free, which covers basic needs.
- **CI/CD (GCP):** 120 min/day Cloud Build is enough for typical development workflows.
- **Data transfer (AWS, first year):** 100 GB/mo covers both test and production egress for the first 12 months.

Services that can't run in free tier on either provider: EKS/GKE control plane ($73/mo), NAT gateways, managed databases at any useful size.

### Q24: On-demand vs reserved vs spot pricing comparison

Yes. Doc 02 has a full pricing model comparison:

| Model | AWS | GCP |
|-------|-----|-----|
| On-demand | Per-second (60s min), no discounts | Per-second (1s min), automatic 20-40% sustained use discounts |
| Spot/Preemptible | Up to 70% off, 2-min warning, no time limit | Up to 91% off, 30-sec warning, 24-hr max |
| Reserved/Committed 1yr | 30-40% off (instance-specific) | 37% off (resource-based, more flexible) |
| Reserved/Committed 3yr | 50-60% off | 55% off |
| Database reserved | Yes (RDS: 35% off 1yr) | No (Cloud SQL always on-demand) |

### Q25: Trade-offs between pricing models

- **On-demand** is the safest — no commitment, but most expensive. Good for unpredictable or new workloads where you don't know usage patterns yet.

- **Spot/Preemptible** is the cheapest but can be interrupted. We use it for the test environment because test workloads can tolerate restarts. You wouldn't use spot for production databases or anything stateful.

- **Reserved/Committed** gives significant savings (30-55%) but locks you in. If you over-estimate usage, you're paying for capacity you don't use. We use this for production since it runs 24/7 with predictable load. GCP's resource-based commitments are more flexible than AWS's instance-specific reservations.

- **Database pricing is the key difference:** AWS RDS offers reserved instances (35% off), but GCP Cloud SQL doesn't. This makes AWS significantly cheaper for production HA databases.

For our project: test uses spot (cheap, disposable), production uses 1-year commitments (predictable, cost-optimized). We didn't go with 3-year commitments because we're still learning and might want to change instance types.

### Q26: Supplementary costs identified

Yes. Doc 02 and doc 03 both cover hidden costs:

- **Data transfer:** Cross-AZ at $0.01/GB, NAT processing at $0.045/GB
- **ALB LCU charges (AWS):** Can double the base cost under real traffic
- **Static IP charges (GCP):** $3.65/mo per IP even when in use
- **CloudWatch logging (AWS):** $0.50/GB ingestion adds up fast
- **Storage accumulation:** Loki generates ~10 GB/month that piles up over a year
- **CI/CD:** Not in main estimates but AWS CodeBuild ~$7.50/mo, GCP Cloud Build free within quota
- **Unexpected scenarios:** Test env left running 24/7, log explosion from bugs, DDoS traffic

### Q27: Pricing references official documentation

Yes. Both doc 02 and doc 03 include tables of official pricing URLs for every service on both providers (EC2, EKS, RDS, VPC/NAT, EBS, Compute Engine, GKE, Cloud SQL, Cloud NAT, Persistent Disk). The actual calculator exports (CSV files) are saved in `docs/data/` so the numbers can be verified.

### Q28: Monthly cost estimate for both providers

Yes. From doc 03:

| Provider | Test | Production | Total Monthly |
|----------|------|------------|---------------|
| AWS | $166.03 | $339.49 | $505.52 |
| GCP | $193.98 | $303.47 | $497.45 |

GCP is $8.07/month cheaper overall (1.6%).

### Q29: Costs broken down by major components

Yes. Doc 03 has per-component tables for all 4 environment/provider combinations, plus a category-level summary:

- **AWS:** Compute 43.5%, Networking 38.9%, Database 11.4%, Storage 2.8%, Monitoring 2.4%
- **GCP:** Compute 40.8%, Database 25.1%, Networking 16.0%, Storage 6.3%

The biggest insight: AWS spends almost 39% on networking (NAT Gateways), GCP spends more on databases but way less on networking.

### Q30: Data transfer costs based on traffic patterns

Yes. Based on the load test measurements (15 GB ingress, 20 GB egress, 100 GB internal monthly):

- **AWS:** $2.70/mo production egress (first 100 GB free for 12 months), $0.20/mo cross-AZ
- **GCP:** $0.00 egress (within 1 TB free tier), $0.30/mo inter-zone

GCP's 1 TB free egress means we effectively pay nothing for outbound data transfer at our scale.

### Q31: Benefits and drawbacks of full cloud implementation

**Benefits:**
- No hardware to buy or maintain (OpEx vs CapEx)
- Scale up/down based on actual demand
- Managed services (databases, Kubernetes control plane) reduce operational burden
- Global availability — deploy in any region
- Built-in HA with multi-AZ deployments
- Automatic backups, point-in-time recovery

**Drawbacks:**
- Ongoing monthly costs that never stop (vs buying hardware once)
- Vendor lock-in — migrating between providers is painful
- Less control over underlying infrastructure
- Costs can spiral if not monitored (the whole reason doc 04 exists)
- Latency to cloud vs local on-prem can matter for some workloads
- You depend on the provider's uptime — their outage is your outage

For this project, cloud makes sense because the scale is small, the team doesn't want to manage hardware, and the ability to scale is important. The drawbacks are manageable with proper cost controls and monitoring.

### Q32: Resource optimization demonstrates free tier maximization

Yes. Doc 02 and doc 04 cover this:

- **GCP 1 TB free egress:** Covers all our outbound traffic indefinitely
- **GCP free monitoring/logging:** Cloud Monitoring is free (6-week retention), Cloud Logging gives 50 GB/mo free
- **GCP Cloud Build:** 120 min/day free for CI builds
- **AWS first-year free tier:** 100 GB egress, t3.micro instances for testing

We also optimize beyond free tiers: spot instances for test (62-70% savings), reserved for production (37% savings), storage lifecycle policies, and test environment auto-shutdown.

### Q33: Hidden costs breakdown

Yes. See the "Hidden Costs" sections in doc 02 and doc 03. Key hidden costs:

- **NAT data processing:** $0.045/GB on both providers — adds ~50% to NAT gateway base cost
- **ALB LCU (AWS):** Usage-based charges that can double the $16 base cost
- **Static IPs (GCP):** $3.65/mo per IP even in use
- **Log ingestion (AWS):** CloudWatch charges $0.50/GB, easy to miss
- **Storage growth:** Loki at 10 GB/month = 120 GB/year of accumulating cost
- **Scaling risks:** DDoS or traffic spikes causing autoscaler to spin up resources
- **API call costs:** S3 PUT requests, Route 53 queries — small individually, add up at scale

### Q34: Billing alert and budget implementation details

Yes. Doc 04 covers:

- **Budget:** $200/mo test, $320/mo production, $520/mo total
- **Alert thresholds:** 50%, 75%, 90%, 100%
- **At 90%:** Auto-stop spot instances in test environment
- **At 100%:** Freeze non-critical scaling
- **AWS:** Uses AWS Budgets (free for up to 2) with SNS notifications
- **GCP:** Uses Cloud Billing budgets with Pub/Sub triggers
- **Anomaly detection:** AWS Cost Anomaly Detection and GCP Recommender Cost Insights

### Q35: Resource monitoring and cost tracking strategy

Yes. Doc 04 defines:

- **Daily:** Check cost dashboard, trending on budget?
- **Weekly:** Review anomaly alerts, clean up orphaned resources
- **Monthly:** Actual vs budget comparison, tag compliance audit
- **Quarterly:** Deep cost analysis, DR drill, commitment renewal review
- **Annually:** Full risk reassessment, provider pricing comparison

Both providers' built-in tools are used: AWS Cost Explorer and GCP Cloud Billing reports. Anomaly detection alerts go to Slack.

### Q36: Approach to cost control mechanisms

Our approach has three layers:

1. **Prevention:** Budget alerts catch problems before they get expensive. Auto-shutdown stops test resources at night. Service quotas cap maximum resource creation to limit blast radius.

2. **Detection:** Cost anomaly detection flags unusual spending patterns. Weekly cleanup scripts find orphaned resources. Tag compliance audits catch untracked resources.

3. **Response:** If costs spike, we have clear thresholds — at 90% freeze test spot instances, at 100% freeze all non-critical scaling. The on-call engineer investigates within 30 minutes.

The goal is that nobody should ever be surprised by the bill.

### Q37: Resource optimization impact on costs

From doc 04:

| Optimization | Monthly Savings |
|-------------|----------------|
| Test env auto-shutdown (nights/weekends) | ~$100-118 |
| Spot instances for test | ~$80 (already applied) |
| Reserved instances for production | ~37% on compute (already applied) |
| Storage lifecycle policies | ~$19-24 |
| Reduce log retention | ~$15 |
| Total potential additional savings | ~$130/month |

These optimizations could bring costs from ~$500/mo down to ~$370/mo — a 26% reduction. The biggest single win is auto-shutting down the test environment outside business hours.

### Q38: Automated cleanup policies specified

Yes. Doc 04 covers:

- **Storage lifecycle:** Loki logs move to cold storage after 30 days (S3 Glacier / GCS Coldline). Prometheus metrics deleted after 15-30 days. DB backups deleted per retention policy.
- **EBS/PD snapshots:** Daily, keep 7 days, auto-delete older ones
- **Tag-based cleanup:** Resources without mandatory tags flagged in weekly review. Resources with ExpiryDate tags auto-deleted after expiry.
- **Orphan detection:** Weekly check for unattached disks, unused IPs, stopped instances. AWS Trusted Advisor and GCP Recommender identify idle resources.

### Q39: Testing methodology for cloud environment

After migration, we need to validate that the cloud environment performs like the local one:

1. **Smoke test:** Deploy the app, hit the health endpoint, verify basic functionality
2. **Load test:** Run the same Locust test (1,000 users, 10 minutes) against the cloud setup and compare response times, error rates, and throughput against the local baseline
3. **Failover test:** Simulate database failover (stop primary, verify auto-failover works)
4. **Networking test:** Verify private subnet isolation, confirm nodes have no public IPs, test NAT gateway and load balancer
5. **Monitoring test:** Verify Prometheus is scraping all targets, Grafana dashboards work, Loki is collecting logs
6. **Cost test:** Let it run for a week and compare actual costs against estimates

The key comparison points are: response time (should be ~56ms like local), failure rate (should stay under 2%), and cost (should match the estimates within 10%).

### Q40: Resource scaling criteria established

Yes. From doc 01:

- **Scale up:** CPU > 70% for 5 minutes OR RAM > 80%
- **Scale down:** CPU < 30% for 10 minutes AND RAM < 50%
- **HPA max replicas:** 10 (to prevent cost runaway)
- **Cluster autoscaler:** Adds nodes when pods can't be scheduled, removes nodes when utilization drops

The thresholds are conservative — we'd rather scale up slightly early than have degraded performance. The max cap on replicas is important as a cost safety net.

### Q41: Benefits and drawbacks of High Availability (HA)

**Benefits:**
- No single point of failure — if one AZ goes down, the app stays up
- Automatic database failover (RTO ~2 min for AWS, <1 min for GCP)
- Load balanced across zones for better performance
- Meets SLA requirements for production workloads

**Drawbacks:**
- **Cost:** HA roughly doubles some costs. Multi-AZ RDS is 2x the single-AZ price. Three NAT gateways instead of one (AWS) adds $73/month.
- **Complexity:** More networking to manage, more things that can go wrong
- **Cross-AZ latency:** Small but measurable latency between AZs (~1ms)
- **Cross-AZ data transfer cost:** $0.01/GB in each direction

In our setup, HA adds roughly $100/month to production costs. For production workloads with real users, this is worth it — the cost of downtime (reputation, lost users) would exceed the HA premium quickly. For test environments, we skip HA to save money since occasional downtime is acceptable.

---

## Extra Questions

### Q42: Depth of infrastructure analysis

The infrastructure analysis is based on actual measurements, not estimates. We set up the full stack locally on Minikube (6 CPU, 8 GB RAM), deployed both environments with the complete monitoring stack, and ran a real load test with 1,000 concurrent users using Locust for 10 minutes.

We found and fixed real bugs (two connection leaks in the Go backend, missing connection pool config) that reduced the failure rate from 10% to 1.2%. The PostgreSQL tuning (shared_buffers, max_connections) was based on connection pool math, not defaults.

Every metric in the report — CPU, RAM, disk, network, storage growth — comes from actual observation during the load test.

### Q43: Depth of resource utilization metrics

We tracked metrics at three levels:

1. **Node level:** CPU (867m/6000m = 10%), RAM (4328Mi/8192Mi = 43%), disk I/O, network throughput
2. **Pod level:** Per-component resource requests and limits, connection pool behavior
3. **Storage level:** PVC usage for every volume (PostgreSQL, Prometheus, Loki, Grafana) in both environments

Growth projections are based on observed rates: PostgreSQL ~5 GB/month, Prometheus ~15 GB/month, Loki ~180 GB/year. These directly informed the cloud storage sizing and cost estimates.

The load test itself generated 121,982 requests at an average of 203 req/sec with 56ms average response time. Before bug fixes, the failure rate was >10%; after fixes, it dropped to 1.20% with only 1 server error.

### Q44: Migration planning and execution strategy

The docs define:

- **Target architecture:** Node groups (main, monitoring, tools), instance types, autoscaling policies
- **Environment parity:** Same app deployed to test and prod with different reliability levels
- **DR strategy:** Daily backups, 7-day PITR, GitOps for app deployment (5-min app recovery), Multi-AZ for HA
- **Risk mitigation:** Budget controls, tag-based cost tracking, automated cleanup, anomaly detection
- **Validation plan:** Re-run load tests against cloud setup, compare against local baseline

The approach is: get the basic infrastructure up, validate with the test environment first, then graduate to production with HA enabled.

### Q45: Cloud provider comparison depth

The comparison covers 6 service categories (compute, database, networking, storage, security, operations) with specific pricing from each provider's Nordic region. It goes beyond just listing services — it explains the practical trade-offs:

- NAT is the biggest differentiator (1 vs 3, $79/mo difference)
- Database HA has the opposite dynamic (AWS 52% cheaper)
- Free tiers have fundamentally different models (12-month vs always-free)
- Pricing models differ in important ways (GCP auto-discounts, AWS reserved flexibility)

The recommendation is nuanced — GCP wins overall but AWS has specific advantages (RDS pricing, spot instances).

### Q46: Pricing navigation and interpretation

All cost estimates were built using the official pricing calculators (calculator.aws and cloud.google.com/products/calculator). The CSV exports from both calculators are saved in `docs/data/` for reproducibility.

Pricing was validated against the per-service pricing pages (EC2, RDS, GKE, Cloud SQL, etc.) for the specific Nordic regions. The estimates include strategies like spot pricing for test, reserved instances for production, and account for hidden costs like NAT data processing, LCU charges, and static IP fees.

The approach was: start with the calculator for the big picture, then cross-reference with individual service pricing pages for details that calculators sometimes miss (like ALB LCU charges or Cloud SQL HA overhead).

### Q47: Overall documentation quality

The documentation is structured into 4 deliverables that match the project requirements:

1. **Infrastructure Analysis Report** — What we have, how it performs, what it needs
2. **Cloud Provider Comparison** — What's available, how they differ, which to pick
3. **Migration Cost Analysis** — How much it costs, broken down by component, with official sources
4. **Risk Assessment & Management Plan** — How we keep costs under control and handle things going wrong

Each doc is self-contained but cross-references the others. Numbers are consistent across all docs (same $505.52 AWS total, same $497.45 GCP total). The CSV pricing data from official calculators is included for verification. The docs are written in plain language without unnecessary jargon.
