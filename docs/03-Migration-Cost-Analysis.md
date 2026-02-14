# Migration Cost Analysis

## What This Document Covers

This is the full cost breakdown for running our application on AWS and GCP. I priced out every component for both a test and production environment, using each provider's official pricing calculator and current regional rates (eu-north-1 for AWS, europe-north1 for GCP).

Both environments run the same sample application: a Go backend, React frontend, and a relational database, all orchestrated on Kubernetes. The test environment is sized for development and QA work, while production is sized for real user traffic with high-availability requirements.

The short version: **GCP is 1.6% cheaper overall** — about $8/month less. The real differences show up in networking and database costs, not compute.

For the pricing model comparison and free tier analysis, see the [Cloud Provider Comparison](02-Cloud-Provider-Comparison.md). This document focuses purely on what we'd actually pay.

---

## Total Monthly Cost Summary

| Provider | Test Env | Production Env | Total Monthly | Annual |
|----------|----------|----------------|---------------|--------|
| AWS | $166.03 | $339.49 | $505.52 | $6,066.36 |
| GCP | $193.98 | $303.47 | $497.45 | $5,969.40 |
| **Difference** | GCP +$27.95 | AWS +$36.02 | AWS +$8.07 | AWS +$96.96 |

GCP's test environment costs more, but its production environment is significantly cheaper. Over a year, GCP saves about $97.

A few things to note about how I built these estimates:

- **Test environment** uses spot/preemptible instances where possible to keep costs down.
- **Production environment** uses reserved instances (AWS) and committed use discounts (GCP) for predictable pricing.
- Both environments run a 3-node Kubernetes cluster with a managed control plane.
- Prices are based on each provider's Nordic region (Stockholm for AWS, Finland for GCP).

---

## AWS Cost Breakdown

### Test Environment — $166.03/month

| Component | Cost | Details |
|-----------|------|---------|
| **EKS cluster** | $73.00 | Managed control plane (flat fee) |
| **EC2 nodes (3× spot)** | $25.23 | main t3.small $5.99, monitoring t3.medium $13.25, tools t3.small $5.99 — spot pricing at 62% discount |
| **RDS database** | $11.32 | db.t4g.micro reserved $8.65, 20GB gp3 storage $1.76, backups $0.91 |
| **NAT Gateway (1×)** | $34.04 | Single NAT for private subnet internet access |
| **Global Load Balancer** | $20.04 | Application Load Balancer |
| **Data egress** | $0.45 | Outbound internet traffic |
| **Route 53 DNS** | $0.90 | Hosted zone + queries |
| **EBS storage** | $1.00 | 12GB gp3 volumes |
| **ECR** | $0.05 | Container image registry |
| **Total** | **$166.03** | |

The EKS control plane at $73/month is the biggest single cost — it's the same whether you run one node or twenty. After that, the NAT Gateway at $34 is the next largest expense just for letting private nodes reach the internet.

### Production Environment — $339.49/month

| Component | Cost | Details |
|-----------|------|---------|
| **EKS cluster** | $73.00 | Same flat fee as test |
| **EC2 nodes (4×)** | $49.65 | 2× main t3.small RI $19.86, monitoring t3.medium RI $19.86, tools t3.small RI $9.93 — all reserved instances |
| **RDS database** | $46.25 | db.t4g.small Multi-AZ reserved $44.61, 50GB gp3×2 $4.40, backups $1.24 |
| **NAT Gateways (3×)** | $107.64 | One per AZ for high availability |
| **Global Load Balancer** | $29.75 | Higher capacity ALB |
| **Data egress** | $2.70 | More outbound traffic in prod |
| **Cross-AZ transfer** | $0.20 | Inter-AZ data movement |
| **Route 53 DNS** | $4.50 | Multiple hosted zones + higher query volume |
| **EBS storage** | $13.38 | 160GB gp3 volumes across nodes |
| **CloudWatch** | $12.18 | Logs $10, metrics $1, alarms $1, dashboard $0.18 |
| **ECR** | $0.05 | Container image registry |
| **Total** | **$339.49** | |

The big jump from test to production comes from two things: **3 NAT Gateways** ($107 vs $34) for multi-AZ redundancy, and the **Multi-AZ RDS** database ($46 vs $11). These alone account for most of the $173 difference between environments.

Production also switches from spot instances to reserved instances. That actually makes compute slightly cheaper per-hour, but you pay regardless of whether the instances are running.

---

## GCP Cost Breakdown

### Test Environment — $193.98/month

| Component | Cost | Details |
|-----------|------|---------|
| **GKE cluster** | $73.00 | Managed control plane (flat fee) |
| **Compute Engine nodes** | $14.71 | GKE cores $8.77, GKE RAM $4.70, infra PD $1.10, plus committed use |
| **Cloud SQL (MySQL)** | $27.36 | f1-micro instance $8.47, 101GB storage $18.89 |
| **Cloud NAT (1×)** | $18.41 | NAT $14.31, processing $0.45, static IP $3.65 |
| **Load Balancer** | $20.53 | LB $20.44, processing $0.09 |
| **Persistent Disk** | $2.24 | 12GB SSD |
| **Inter-zone transfer** | $0.05 | Minimal cross-zone traffic |
| **Cloud DNS** | $0.60 | Managed zone + queries |
| **Total** | **$193.98** | |

GCP's test environment is $28 more than AWS, mainly because of the **Cloud SQL storage** ($18.89 for 101GB — GCP's minimum allocation is larger) and GCP charging $3.65/month for static IPs even when they're in use.

### Production Environment — $303.47/month

| Component | Cost | Details |
|-----------|------|---------|
| **GKE cluster** | $73.00 | Same flat fee |
| **Compute Engine nodes** | $42.45 | GKE cores $8.77, GKE RAM $4.70, infra PD $1.10, plus committed use |
| **Cloud SQL (PostgreSQL)** | $97.65 | 2 vCPU $66.28, RAM $21.08, 55GB storage $10.29 |
| **Cloud NAT (1×)** | $20.21 | NAT $14.31, processing $2.25, static IP $3.65 |
| **Load Balancer** | $21.34 | LB $20.44, processing $0.90 |
| **Persistent Disk** | $28.95 | 146GB SSD $27.30, snapshots $1.65 |
| **Inter-zone transfer** | $0.30 | Cross-zone traffic |
| **Cloud DNS** | $0.60 | Managed zone + queries |
| **Logging** | $0.05 | Minimal log ingestion beyond free tier |
| **Monitoring** | Free | Included with GKE |
| **Total** | **$303.47** | |

GCP production is **$36 cheaper than AWS production**. The biggest reason: GCP only needs **one Cloud NAT** ($20 vs AWS's three NATs at $108). Even though the Cloud SQL database is pricier ($98 vs $46), the networking savings more than make up for it.

One thing to call out: Cloud SQL for PostgreSQL in production is the single most expensive line item on GCP at $97.65/month. That's because we're running a proper 2-vCPU instance with dedicated RAM — the f1-micro shared instance in test wouldn't cut it for production workloads.

---

## Where the Money Actually Goes

Here's what the cost split looks like at a high level. This makes it easier to see where each provider's money actually goes:

### AWS ($505.52/month)

| Category | Test | Production | Total | % of Total |
|----------|------|------------|-------|------------|
| Compute | $98.23 | $121.79 | $220.02 | 43.5% |
| Networking | $55.43 | $141.35 | $196.78 | 38.9% |
| Database | $11.32 | $46.25 | $57.57 | 11.4% |
| Storage | $1.00 | $13.38 | $14.38 | 2.8% |
| Monitoring | — | $12.18 | $12.18 | 2.4% |
| Other | $0.05 | $0.05 | $0.10 | ~0% |

### GCP ($497.45/month)

| Category | Test | Production | Total | % of Total |
|----------|------|------------|-------|------------|
| Compute | $87.71 | $115.45 | $203.16 | 40.8% |
| Database | $27.36 | $97.65 | $125.01 | 25.1% |
| Networking | $38.94 | $40.46 | $79.40 | 16.0% |
| Storage | $2.24 | $28.95 | $31.19 | 6.3% |
| Other | $0.65 | $0.95 | $1.60 | 0.3% |
| Monitoring | — | Free | Free | 0% |

The takeaway: AWS spends almost 39% on networking (NAT Gateways are expensive). GCP spends more on databases but way less on networking.

This is the most important insight from the whole analysis. If you're picking between providers based on cost, the question isn't really "which has cheaper VMs?" — compute costs are nearly identical. It's about **how much you'll pay for everything around the VMs**: networking, managed databases, and monitoring.

---

## Hidden Costs That Aren't in the Estimates

These are costs that don't show up in the pricing calculators but will hit the bill eventually. I've tried to quantify each one so there are no surprises after migration.

### Data Transfer

- **AWS**: First 100GB/month free for 12 months, then $0.09/GB. Production egress estimated at $2.70/month.
- **GCP**: 1TB/month free egress — always, not just the first year. Production egress: effectively $0.

### Storage Growth (Logs)

Loki generates roughly 10GB of logs per month. This adds up over time and is easy to overlook:

- **AWS**: EBS growth adds ~$0.88/month. CloudWatch logging costs $10/month on top of that.
- **GCP**: PD SSD growth adds ~$1.70/month. But Cloud Logging is free for the first 50GB/month, so basic logging costs nothing extra.

### Static IP Addresses

- **AWS**: Free when attached to a running instance.
- **GCP**: $3.65/month per static IP even when it's actively in use. This is already factored into the estimates above, but it's worth knowing about.

### CI/CD Pipeline

Not included in either estimate since we plan to run GitLab runners on the cluster itself. But if we ever want managed CI/CD:

- **AWS CodeBuild**: ~$7.50/month for our expected usage.
- **GCP Cloud Build**: Free tier gives 120 build-minutes/day, which should cover us.

### Cross-AZ Traffic

Both providers charge for traffic between availability zones, but it's minimal for our setup:

- **AWS**: $0.20/month estimated for production cross-AZ traffic at $0.01/GB per direction.
- **GCP**: $0.30/month for inter-zone transfers at $0.01/GB.

This could grow if we add more services that communicate across zones, but for now it's negligible. Worth monitoring over time though.

---

## Cost Optimization Opportunities

There's room to bring costs down on either provider. These are realistic optimizations we could implement without changing the architecture:

| Optimization | Estimated Savings | Notes |
|-------------|-------------------|-------|
| Auto-shutdown test environment (nights/weekends) | ~$80/month | Schedule-based scaling to zero |
| Reduce log retention period | ~$15/month | Keep 7 days instead of 30 |
| Use managed monitoring instead of self-hosted | ~$30/month | Drop Prometheus/Grafana nodes, use provider tools |
| Storage lifecycle policies | ~$5/month | Auto-delete old snapshots and artifacts |
| **Total potential savings** | **~$130/month** | About 26% reduction |

The auto-shutdown alone would save the most. The test environment doesn't need to run 24/7 — scheduling it to only run during working hours (roughly 40% of the week) would cut that cost significantly.

With the $130/month in optimizations applied, our total monthly cost would drop from ~$500 to ~$370 — bringing the annual cost under $4,500.

---

## Recommendation

**GCP is the better choice for this project.** The cost difference is small ($8/month), but GCP has several practical advantages that tip the balance:

1. **Lower networking costs** — Single Cloud NAT vs three NAT Gateways saves $87/month in production alone.
2. **Free monitoring and logging** — Cloud Monitoring is included; Cloud Logging has a generous free tier. AWS CloudWatch costs $12/month and grows with usage.
3. **Better free tier for egress** — 1TB always-free vs 100GB for 12 months.
4. **Geography** — GCP's europe-north1 is in Finland, which gives us lower latency to our target users.
5. **Kubernetes heritage** — Google built Kubernetes. GKE tends to get features first and has tighter integration.

The cost savings are modest, but when combined with the operational benefits, GCP is the clear winner for this particular project. If the project's needs change (e.g., heavy use of AWS-specific services like Lambda or DynamoDB), this recommendation should be revisited.

---

## Pricing Sources

All estimates were built using each provider's official pricing calculators with Nordic region pricing. The CSV exports from each calculator are included in the `docs/data/` directory so you can verify the numbers or adjust them if pricing changes.

Pricing was captured as of the project start date. Cloud pricing changes frequently, so these numbers should be re-validated before any final procurement decisions.

### AWS (eu-north-1, Stockholm)

- **Pricing Calculator**: [calculator.aws](https://calculator.aws/)
- **Calculator Export**: [docs/data/Estimate-aws.csv](data/Estimate-aws.csv)
- **EC2 Pricing**: [aws.amazon.com/ec2/pricing/on-demand](https://aws.amazon.com/ec2/pricing/on-demand/?nc1=h_ls)
- **EKS Pricing**: [aws.amazon.com/eks/pricing](https://aws.amazon.com/eks/pricing/)
- **RDS Pricing**: [aws.amazon.com/rds/mysql/pricing](https://aws.amazon.com/rds/mysql/pricing/)
- **NAT Gateway**: [aws.amazon.com/vpc/pricing](https://aws.amazon.com/vpc/pricing/)
- **EBS Pricing**: [aws.amazon.com/ebs/pricing](https://aws.amazon.com/ebs/pricing/)

### GCP (europe-north1, Finland)

- **Pricing Calculator**: [cloud.google.com/products/calculator](https://cloud.google.com/products/calculator)
- **Test Export**: [docs/data/Estimate-google-test.csv](data/Estimate-google-test.csv)
- **Production Export**: [docs/data/Estimate-google-production.csv](data/Estimate-google-production.csv)
- **Compute Engine**: [cloud.google.com/compute/vm-instance-pricing](https://cloud.google.com/compute/vm-instance-pricing)
- **GKE Pricing**: [cloud.google.com/kubernetes-engine/pricing](https://cloud.google.com/kubernetes-engine/pricing)
- **Cloud SQL**: [cloud.google.com/sql/pricing](https://cloud.google.com/sql/pricing)
- **Cloud NAT**: [cloud.google.com/nat/pricing](https://cloud.google.com/nat/pricing)
- **Persistent Disk**: [cloud.google.com/compute/disks-image-pricing](https://cloud.google.com/compute/disks-image-pricing)

---

*This analysis is part of the Cloud Cartographer project. For infrastructure architecture details, see [01-Infrastructure Analysis Report](01-infrastructure-analysis-report.md). For provider feature comparison and free tier analysis, see [02-Cloud Provider Comparison](02-Cloud-Provider-Comparison.md). For risk assessment, see [04-Risk Assessment & Management Plan](04-Risk-Assessment-Management-Plan.md).*
