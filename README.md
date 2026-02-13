# Auro Group ITSM Platform

> **Open-source IT Service Management solution** built on [Zammad](https://zammad.org/) deployed to Google Cloud Platform.

---

## 📋 Overview

This repository contains **all deployable artifacts** for the Auro Group ITSM platform, which replaces Freshdesk with a self-hosted Zammad instance on GCP. The platform handles ~1,000 tickets/month from ~300 end users across 14 SAP consultant subgroups.

**Key Capabilities:**
- 📧 Email-to-ticket creation via Microsoft 365 integration
- 🏷️ Custom ticket numbering (`TXXXXX-YY` format)
- ⚡ First-response auto-assignment to consultants
- ⏰ 24-hour SLA with automatic escalation alerts
- 📊 Bi-monthly automated analytics reports (PDF + Excel)
- 🗄️ 15-month data retention with automated archival

---

## 📁 Directory Structure

```
ITSM/
├── terraform/                      # Phase 1: GCP Infrastructure as Code
│   ├── main.tf                     # VPC, subnets, firewall rules
│   ├── compute.tf                  # GCE instances (Zammad + ES)
│   ├── database.tf                 # Cloud SQL + Memorystore
│   ├── loadbalancer.tf             # HTTPS LB + SSL certificate
│   ├── dns.tf                      # Cloud DNS
│   ├── storage.tf                  # GCS bucket + Secret Manager
│   ├── serverless.tf               # Cloud Function + Scheduler
│   ├── monitoring.tf               # Uptime checks + alert policies
│   ├── variables.tf                # Configurable parameters
│   └── outputs.tf                  # Key output values
│
├── docker/                         # Phase 2: Application Deployment
│   ├── docker-compose.yml          # Zammad services (external DB/Redis)
│   ├── .env.example                # Environment variable template
│   └── nginx.conf                  # Reverse proxy + WebSocket
│
├── scripts/                        # Deployment & Setup Scripts
│   ├── install_zammad.sh           # App server bootstrap (GCE startup)
│   ├── install_elasticsearch.sh    # ES server bootstrap (GCE startup)
│   └── setup_groups_users.sh       # Create groups + consultants via API
│
├── zammad-config/                  # Phase 3: Zammad Configuration
│   ├── custom_ticket_number.rb     # TXXXXX-YY ticket number generator
│   ├── triggers.yaml               # Auto-ack, assignment, escalation
│   ├── sla.yaml                    # 24-hour SLA + business calendar
│   ├── data_retention.rake         # 15-month archival rake task
│   └── es_ilm_policy.json          # Elasticsearch index lifecycle
│
├── cloud-functions/                # Phase 4: Serverless Reporting
│   └── bimonthly-report/
│       ├── main.py                 # Report generator (PDF + Excel)
│       └── requirements.txt        # Python dependencies
│
└── docs/                           # Design Documents
    ├── 01_Tech_Stack.md
    ├── 02_Architecture_Design.md
    ├── 03_Functional_Design.md
    ├── 04_Technical_Design.md
    ├── 05_Implementation_Guide.md
    └── 06_Documentation.md
```

---

## 🛠️ Prerequisites

| Tool          | Version   | Purpose                               |
|---------------|-----------|---------------------------------------|
| Terraform     | ≥ 1.5     | Infrastructure provisioning           |
| Docker        | ≥ 24.x    | Container runtime                     |
| Docker Compose| ≥ 2.x     | Service orchestration                 |
| gcloud CLI    | Latest    | GCP management                        |
| Python        | 3.12      | Cloud Function (bi-monthly reports)   |

---

## 🚀 Quickstart Deployment

### 1. Provision Infrastructure

```bash
cd terraform/
cp terraform.tfvars.example terraform.tfvars   # Fill in your values
terraform init
terraform plan
terraform apply
```

### 2. Deploy Zammad

```bash
# SSH into the Zammad app VM
gcloud compute ssh zammad-app-01 --zone=asia-south1-a

# Copy files and start services
cd /opt/zammad-docker/docker/
cp .env.example .env                            # Fill in IPs from terraform output
docker-compose up -d
```

### 3. Configure Zammad

```bash
# After Zammad is running, set up groups and users
export ZAMMAD_URL="https://helpdesk.aurogroup.com"
export ZAMMAD_TOKEN="your-admin-api-token"
bash scripts/setup_groups_users.sh
```

### 4. Configure Email Channel

1. Register Azure AD app in M365 tenant
2. Configure email channel in Zammad Admin → Channels → Email
3. Set up Microsoft Graph API or IMAP/SMTP connection
4. See `04_Technical_Design.md` for full instructions

### 5. Apply Elasticsearch ILM Policy

```bash
curl -X PUT "http://<ES_PRIVATE_IP>:9200/_ilm/policy/zammad-lifecycle" \
  -H "Content-Type: application/json" \
  -d @zammad-config/es_ilm_policy.json
```

---

## 📊 Estimated Monthly Cost

| Service             | Estimated Cost |
|---------------------|----------------|
| Zammad GCE (e2-std-4) | $100           |
| Elasticsearch GCE (e2-std-2) | $50     |
| Cloud SQL (PostgreSQL) | $70           |
| Memorystore (Redis)  | $35            |
| Load Balancer + SSL  | $25            |
| GCS + Networking     | $15            |
| **Total**           | **~$295–375/mo** |

---

## 📚 Documentation

- **[Tech Stack](01_Tech_Stack.md)** — Technology decisions and rationale
- **[Architecture](02_Architecture_Design.md)** — System architecture and diagrams
- **[Functional Design](03_Functional_Design.md)** — Requirements and user stories
- **[Technical Design](04_Technical_Design.md)** — Detailed technical specifications
- **[Implementation Guide](05_Implementation_Guide.md)** — Phased deployment plan
- **[Operations Guide](06_Documentation.md)** — Admin, consultant, and user guides

---

## 📄 License

Zammad Community Edition — AGPLv3  
Infrastructure code — Internal use only (Auro Group)
