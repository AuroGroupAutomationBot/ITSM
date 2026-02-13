# Tech Stack — Auro Group ITSM Solution

| Document       | Version | Date       | Author                   |
|----------------|---------|------------|--------------------------|
| Tech Stack     | 1.0     | 2026-02-13 | Solution Architecture Team |

---

## 1. Executive Summary

This document outlines the technology stack selected for the Auro Group ITSM solution, replacing Freshdesk with a fully open-source, self-hosted platform deployed on Google Cloud Platform (GCP). The chosen stack balances enterprise-grade reliability with cost efficiency and extensibility.

---

## 2. Core ITSM Platform: Zammad

| Attribute         | Detail                                                       |
|-------------------|--------------------------------------------------------------|
| **Product**       | Zammad Community Edition                                     |
| **Version**       | 6.x (latest stable)                                         |
| **License**       | GNU AGPLv3 (fully open-source)                              |
| **Website**       | https://zammad.org                                           |
| **Why Zammad?**   | Native M365/Exchange integration, modern web UI, REST/GraphQL API, real-time WebSocket updates, SLA management, email-to-ticket, multi-group support, mobile-responsive UI |

### 2.1 Alternatives Evaluated & Rejected

| Product       | Reason for Rejection                                                                 |
|---------------|--------------------------------------------------------------------------------------|
| osTicket      | Limited modern UI, no real-time dashboard, weak SLA engine                          |
| GLPI          | Primarily asset management; helpdesk is secondary, complex UI                       |
| FreeScout     | Lightweight — lacks SLA tracking, analytics, group management at required depth     |
| Request Tracker| Dated UI, steep learning curve, poor mobile experience                              |
| OTRS (CE)     | Community edition discontinued in favor of commercial model                         |

---

## 3. Full Technology Stack

### 3.1 Application Layer

| Component              | Technology                    | Purpose                                 |
|------------------------|-------------------------------|-----------------------------------------|
| ITSM Platform          | Zammad 6.x                   | Core ticketing, email processing, SLA   |
| Web Server / Reverse Proxy | Nginx 1.24+               | TLS termination, static assets, proxy   |
| Application Runtime    | Ruby on Rails 7.x            | Zammad backend framework                |
| Real-time Engine       | WebSocket (ActionCable)       | Real-time dashboard updates             |
| Background Jobs        | Sidekiq + Redis               | Async email processing, scheduled tasks |
| Search Engine          | Elasticsearch 8.x            | Full-text search, ticket indexing       |

### 3.2 Data Layer

| Component         | Technology               | Purpose                                     |
|-------------------|--------------------------|---------------------------------------------|
| Primary Database  | PostgreSQL 15+           | Ticket data, user accounts, configuration   |
| Cache / Queue     | Redis 7.x               | Session cache, Sidekiq job queue, pub/sub   |
| File Storage      | Google Cloud Storage (GCS) | Email attachments, exported reports        |

### 3.3 Infrastructure Layer (GCP)

| Component                  | GCP Service                          | Purpose                                       |
|----------------------------|--------------------------------------|-----------------------------------------------|
| Compute                   | Google Compute Engine (GCE)          | Hosting Zammad application                    |
| Container Orchestration    | Google Kubernetes Engine (GKE)       | Future option for horizontal scaling (not in current deployment) |
| Managed Database           | Cloud SQL for PostgreSQL             | Managed, auto-backup PostgreSQL               |
| Managed Cache              | Memorystore for Redis                | Managed Redis                                 |
| Object Storage             | Google Cloud Storage                  | Attachments, report exports                   |
| Load Balancer              | Cloud Load Balancing                  | HTTPS termination, traffic distribution       |
| DNS                        | Cloud DNS                             | helpdesk.aurogroup.com resolution             |
| SSL/TLS                    | Google-managed SSL Certificates       | Automatic certificate management              |
| Monitoring                 | Cloud Monitoring + Cloud Logging      | System health, alerting, log aggregation      |
| Secrets Management         | Secret Manager                        | API keys, DB credentials, SMTP passwords      |
| Scheduled Jobs             | Cloud Scheduler + Cloud Functions     | Bi-monthly report generation & email delivery |

### 3.4 Email Integration

| Component               | Technology                           | Purpose                                    |
|--------------------------|--------------------------------------|--------------------------------------------|
| Inbound Email            | Microsoft 365 / Exchange Online      | Helpdesk@aurogroup.com mailbox            |
| Email Protocol (Inbound) | Microsoft Graph API (OAuth 2.0)      | Polling/push for incoming emails           |
| Email Protocol (Outbound)| SMTP via Microsoft 365               | Sending acknowledgments, replies, reports  |
| Email Threading          | Zammad built-in (subject + ticket ID)| Conversation threading via `[TXXXXX-YY]`  |

### 3.5 Reporting & Analytics

| Component                | Technology                      | Purpose                                    |
|--------------------------|---------------------------------|--------------------------------------------|
| Real-time Dashboard      | Zammad built-in reporting       | Live ticket counts, status, trends         |
| Custom Analytics         | Custom Rails + SQL views        | Extended KPIs, SLA compliance, workload    |
| Bi-monthly Reports       | Cloud Function (Python)         | PDF/Excel generation and email delivery    |
| PDF Generation           | WeasyPrint / ReportLab (Python) | PDF report formatting                      |
| Excel Generation         | openpyxl (Python)               | Excel report with analytics data           |
| Charts in Reports        | Matplotlib / Plotly             | Charts embedded in PDF reports             |

### 3.6 Security

| Component             | Technology                     | Purpose                              |
|-----------------------|--------------------------------|--------------------------------------|
| Authentication        | Zammad built-in (local accounts)| Username/password login             |
| Password Hashing      | bcrypt                         | Secure password storage              |
| TLS/SSL               | Google-managed certificates    | Encryption in transit                |
| Encryption at Rest    | GCP default encryption         | Data encryption at rest              |
| Network Security      | VPC + Firewall Rules           | Network isolation                    |
| WAF                   | Cloud Armor (optional)         | Web application firewall             |

### 3.7 DevOps & Deployment

| Component          | Technology                    | Purpose                              |
|--------------------|-------------------------------|--------------------------------------|
| Containerization   | Docker                        | Application packaging                |
| Orchestration      | Docker Compose                | Multi-container management           |
| CI/CD              | Cloud Build (future)          | Automated deployment pipeline (not in initial deployment) |
| Infrastructure as Code | Terraform                 | GCP resource provisioning            |
| Backup             | Cloud SQL automated backups + GCS | Database and file backup          |
| Log Management     | Cloud Logging                 | Centralized logging                  |

---

## 4. Version Compatibility Matrix

| Component       | Minimum Version | Recommended Version | Notes                    |
|-----------------|-----------------|---------------------|--------------------------|
| Zammad          | 6.0             | 6.x (latest)       | Community Edition        |
| PostgreSQL      | 14              | 15+                 | Via Cloud SQL            |
| Redis           | 6.2             | 7.x                | Via Memorystore          |
| Elasticsearch   | 7.17            | 8.x                | Self-hosted on GCE       |
| Ruby            | 3.1             | 3.2+                | Zammad dependency        |
| Node.js         | 18              | 20 LTS              | Zammad asset pipeline    |
| Nginx           | 1.22            | 1.24+               | Reverse proxy            |
| Docker          | 24.0            | 25.x                | Container runtime        |
| Terraform       | 1.5             | 1.7+                | IaC provisioning         |

---

## 5. Licensing Summary

| Component        | License       | Cost      |
|------------------|---------------|-----------|
| Zammad CE        | AGPLv3        | Free      |
| PostgreSQL       | PostgreSQL    | Free      |
| Redis            | BSD-3         | Free      |
| Elasticsearch    | SSPL / Apache | Free (CE) |
| Nginx            | BSD-2         | Free      |
| Docker           | Apache 2.0    | Free      |
| Terraform        | BSL 1.1       | Free      |
| GCP Services     | Commercial    | Pay-as-use|
| Microsoft 365    | Commercial    | Existing  |

> **Note:** The only paid components are GCP infrastructure (pay-as-you-go) and the existing Microsoft 365 subscription. All software is open-source.

---

## 6. Estimated Monthly GCP Cost

| Service                          | Specification              | Est. Monthly Cost (USD) |
|----------------------------------|----------------------------|-------------------------|
| Compute Engine (Zammad App)      | e2-standard-4 (4 vCPU, 16 GB) | $100–120             |
| Compute Engine (Elasticsearch)   | e2-standard-2 (2 vCPU, 8 GB)  | $50–65               |
| Cloud SQL (PostgreSQL)           | db-custom-2-8192, 100 GB SSD  | $80–100              |
| Memorystore (Redis)              | Basic, 1 GB                    | $30–35               |
| Cloud Storage                    | 50 GB Standard                 | $1–2                 |
| Cloud Load Balancer              | Standard                       | $18–25               |
| Cloud DNS                        | 1 zone                         | $0.50                |
| Cloud Monitoring / Logging       | Basic                          | $10–20               |
| Cloud Scheduler                  | 2 jobs                         | <$1                  |
| Cloud Functions (reports)        | Invocations + compute          | <$5                  |
| **Total Estimated**              |                                | **$295–375/month**   |

> These are estimates for ~1000 tickets/month with ~300 users. Costs may vary with actual usage.

---

*End of Tech Stack Document*
