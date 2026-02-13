# Architecture Design — Auro Group ITSM Solution

| Document            | Version | Date       | Author                   |
|---------------------|---------|------------|--------------------------|
| Architecture Design | 1.0     | 2026-02-13 | Solution Architecture Team |

---

## 1. Overview

This document describes the system architecture for the Auro Group ITSM platform, hosted on Google Cloud Platform (GCP), powered by Zammad (open-source), integrating with Microsoft 365 for email operations, and accessible at **https://helpdesk.aurogroup.com**.

---

## 2. High-Level Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                              END USERS (~300)                                   │
│                    Send emails to Helpdesk@aurogroup.com                        │
└──────────────────────────────────┬──────────────────────────────────────────────┘
                                   │
                                   ▼
┌─────────────────────────────────────────────────────────────────────────────────┐
│                        MICROSOFT 365 / EXCHANGE ONLINE                          │
│                                                                                 │
│  ┌──────────────────┐    ┌──────────────────┐    ┌────────────────────┐         │
│  │  Helpdesk@auro   │    │  Microsoft Graph  │    │  SMTP Relay        │         │
│  │  group.com       │    │  API (OAuth 2.0)  │    │  (Outbound Email)  │         │
│  │  (Shared Mailbox)│    │                    │    │                    │         │
│  └────────┬─────────┘    └────────┬───────────┘    └────────▲───────────┘         │
│           │                       │                         │                    │
└───────────┼───────────────────────┼─────────────────────────┼────────────────────┘
            │                       │                         │
            ▼                       ▼                         │
┌─────────────────────────────────────────────────────────────────────────────────┐
│                          GOOGLE CLOUD PLATFORM (GCP)                            │
│                                                                                 │
│  ┌─────────────────────────────────────────────────────────────────────────┐    │
│  │                        VPC Network (10.0.0.0/16)                        │    │
│  │                                                                         │    │
│  │   ┌───────────────────────────────────────────────────────────┐         │    │
│  │   │              Cloud Load Balancer (HTTPS)                  │         │    │
│  │   │          helpdesk.aurogroup.com (Port 443)                │         │    │
│  │   │          Google-Managed SSL Certificate                   │         │    │
│  │   └──────────────────────┬────────────────────────────────────┘         │    │
│  │                          │                                              │    │
│  │                          ▼                                              │    │
│  │   ┌──────────────────────────────────────────────────────────┐         │    │
│  │   │                APPLICATION TIER                           │         │    │
│  │   │                                                           │         │    │
│  │   │   ┌────────────────────┐    ┌─────────────────────┐      │         │    │
│  │   │   │   Nginx Reverse    │    │   Zammad App Server  │      │         │    │
│  │   │   │   Proxy            │───▶│   (Rails + Puma)     │      │         │    │
│  │   │   │   (Port 80/443)    │    │   (Port 3000)        │      │         │    │
│  │   │   └────────────────────┘    └──────────┬────────────┘      │         │    │
│  │   │                                        │                   │         │    │
│  │   │   ┌────────────────────┐    ┌──────────▼────────────┐      │         │    │
│  │   │   │  WebSocket Server  │    │  Sidekiq Workers      │      │         │    │
│  │   │   │  (Real-time)       │    │  (Background Jobs)    │      │         │    │
│  │   │   └────────────────────┘    └──────────┬────────────┘      │         │    │
│  │   │                                        │                   │         │    │
│  │   │   GCE Instance: e2-standard-4          │                   │         │    │
│  │   │   (4 vCPU, 16 GB RAM)                  │                   │         │    │
│  │   └────────────────────────────────────────┼───────────────────┘         │    │
│  │                                            │                            │    │
│  │              ┌─────────────────────────────┼──────────────────┐          │    │
│  │              │          DATA TIER          │                  │          │    │
│  │              │                             │                  │          │    │
│  │              │  ┌──────────────────┐  ┌────▼──────────────┐  │          │    │
│  │              │  │  Cloud SQL       │  │  Memorystore      │  │          │    │
│  │              │  │  (PostgreSQL 15) │  │  (Redis 7.x)      │  │          │    │
│  │              │  │  HA, Auto-backup │  │  Session + Queue   │  │          │    │
│  │              │  │  100 GB SSD      │  │  1 GB Basic        │  │          │    │
│  │              │  └──────────────────┘  └───────────────────┘  │          │    │
│  │              │                                                │          │    │
│  │              │  ┌──────────────────┐  ┌───────────────────┐  │          │    │
│  │              │  │  Elasticsearch   │  │  Cloud Storage    │  │          │    │
│  │              │  │  8.x (GCE)       │  │  (GCS Bucket)     │  │          │    │
│  │              │  │  Full-text search│  │  Attachments &    │  │          │    │
│  │              │  │  e2-standard-2   │  │  Report exports   │  │          │    │
│  │              │  └──────────────────┘  └───────────────────┘  │          │    │
│  │              └────────────────────────────────────────────────┘          │    │
│  │                                                                         │    │
│  │   ┌──────────────────────────────────────────────────────────┐         │    │
│  │   │              REPORTING & SCHEDULED SERVICES               │         │    │
│  │   │                                                           │         │    │
│  │   │   ┌────────────────────┐    ┌─────────────────────┐      │         │    │
│  │   │   │  Cloud Scheduler   │───▶│  Cloud Function      │      │         │    │
│  │   │   │  (Bi-monthly cron) │    │  (Python 3.12)       │      │         │    │
│  │   │   │  1st & 15th of     │    │  - Query Zammad API  │      │         │    │
│  │   │   │  each month        │    │  - Generate PDF/XLSX │      │         │    │
│  │   │   └────────────────────┘    │  - Send via M365 SMTP│      │         │    │
│  │   │                             └─────────────────────┘      │         │    │
│  │   └──────────────────────────────────────────────────────────┘         │    │
│  │                                                                         │    │
│  │   ┌──────────────────────────────────────────────────────────┐         │    │
│  │   │              OBSERVABILITY                                │         │    │
│  │   │                                                           │         │    │
│  │   │   Cloud Monitoring  │  Cloud Logging  │  Secret Manager   │         │    │
│  │   └──────────────────────────────────────────────────────────┘         │    │
│  │                                                                         │    │
│  └─────────────────────────────────────────────────────────────────────────┘    │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘
                                   │
                                   ▼
┌─────────────────────────────────────────────────────────────────────────────────┐
│                      CONSULTANTS & SUPER ADMIN                                  │
│            Access via https://helpdesk.aurogroup.com                            │
│            (Desktop / Mobile Browser)                                           │
└─────────────────────────────────────────────────────────────────────────────────┘
```

---

## 3. Component Architecture

### 3.1 Email Processing Pipeline

```
┌──────────┐    ┌────────────────┐    ┌──────────────────┐    ┌──────────────────┐
│ End User │───▶│ M365 Mailbox   │───▶│ Zammad Email     │───▶│ Ticket Created   │
│ sends    │    │ Helpdesk@auro  │    │ Channel (Graph   │    │ T00001-26        │
│ email    │    │ group.com      │    │ API / IMAP poll) │    │                  │
└──────────┘    └────────────────┘    └──────────────────┘    └────────┬─────────┘
                                                                       │
                                              ┌────────────────────────┤
                                              ▼                        ▼
                                     ┌─────────────────┐    ┌──────────────────┐
                                     │ Auto-ack email   │    │ Notify all       │
                                     │ sent to end user │    │ consultants      │
                                     │ with ticket ID   │    │ (broadcast)      │
                                     └─────────────────┘    └──────────────────┘
                                                                       │
                                                                       ▼
                                                            ┌──────────────────┐
                                                            │ First consultant │
                                                            │ to respond gets  │
                                                            │ auto-assigned    │
                                                            └──────────────────┘
```

### 3.2 Ticket Lifecycle State Machine

```
                    ┌──────────┐
          ┌────────▶│  NEW     │◀──────────┐
          │         └────┬─────┘           │
          │              │                 │
          │    Consultant responds         │
          │              │                 │
          │              ▼                 │
          │     ┌──────────────┐           │
    New   │     │ IN-PROGRESS  │           │  New email
    Email │     └──┬───────┬───┘           │  (same subject
          │        │       │               │   = threaded)
          │        │       │               │
          │        ▼       ▼               │
          │  ┌──────────┐ ┌──────────────┐ │
          │  │ AWAITING │ │  REASSIGN    │─┘
          │  │ USER     │ │  (by Admin)  │
          │  │ RESPONSE │ └──────────────┘
          │  └────┬─────┘
          │       │
          │  User responds
          │       │
          │       ▼
          │  ┌──────────────┐
          │  │ IN-PROGRESS  │
          │  └──────┬───────┘
          │         │
          │   Resolved
          │         │
          │         ▼
          │  ┌──────────────┐
          │  │  COMPLETED   │
          │  └──────┬───────┘
          │         │
          │   User replies after
          │   completion
          │         │
          │         ▼
          │  ┌──────────────┐
          └──│  REOPENED    │
             └──────────────┘
```

### 3.3 Escalation Flow

```
┌──────────────┐     24 hrs (business days)     ┌──────────────────┐
│ Ticket in    │──────────────────────────────▶  │ Escalation       │
│ NEW status   │    No response from any        │ Triggered        │
│              │    consultant                  │                  │
└──────────────┘                                └────────┬─────────┘
                                                         │
                                           ┌─────────────┼────────────┐
                                           ▼             ▼            ▼
                                   ┌─────────────┐ ┌──────────┐ ┌──────────┐
                                   │ Email to    │ │ Dashboard │ │ Ticket   │
                                   │ Super Admin │ │ Alert     │ │ flagged  │
                                   │             │ │           │ │ Escalated│
                                   └─────────────┘ └──────────┘ └──────────┘
```

---

## 4. Network Architecture

### 4.1 VPC Design

| Resource         | Subnet           | CIDR           | Region           |
|------------------|------------------|----------------|------------------|
| Application VMs  | app-subnet       | 10.0.1.0/24    | asia-south1      |
| Data Services    | data-subnet      | 10.0.2.0/24    | asia-south1      |
| Serverless VPC   | serverless-connector | 10.0.3.0/28 | asia-south1      |

### 4.2 Firewall Rules

| Rule Name                  | Direction | Source            | Target         | Ports     | Action |
|---------------------------|-----------|-------------------|----------------|-----------|--------|
| allow-https-ingress       | Ingress   | 0.0.0.0/0         | Load Balancer  | 443       | Allow  |
| allow-http-redirect       | Ingress   | 0.0.0.0/0         | Load Balancer  | 80        | Allow  |
| allow-lb-to-app           | Ingress   | Load Balancer     | App Tier       | 3000      | Allow  |
| allow-app-to-db           | Ingress   | App Subnet        | Data Subnet    | 5432      | Allow  |
| allow-app-to-redis        | Ingress   | App Subnet        | Data Subnet    | 6379      | Allow  |
| allow-app-to-es           | Ingress   | App Subnet        | Data Subnet    | 9200      | Allow  |
| deny-all-ingress          | Ingress   | 0.0.0.0/0         | All            | All       | Deny   |
| allow-egress-internet     | Egress    | All               | 0.0.0.0/0      | 443, 587  | Allow  |

### 4.3 DNS Configuration

| Record    | Type  | Value                        | TTL  |
|-----------|-------|-------------------------------|------|
| helpdesk  | A     | Cloud LB External IP          | 300  |
| helpdesk  | AAAA  | Cloud LB External IPv6 (opt.) | 300  |

---

## 5. Data Architecture

### 5.1 Database Schema (Key Tables)

```
┌──────────────────┐       ┌──────────────────┐      ┌──────────────────┐
│     users         │       │    tickets        │      │    groups         │
├──────────────────┤       ├──────────────────┤      ├──────────────────┤
│ id (PK)          │       │ id (PK)          │      │ id (PK)          │
│ login            │       │ number (T00001)  │      │ name             │
│ firstname        │       │ title (subject)  │      │ active           │
│ lastname         │       │ state_id (FK)    │      │ parent_group_id  │
│ email            │◀──────│ owner_id (FK)    │      └────────┬─────────┘
│ password_hash    │       │ customer_id (FK) │               │
│ role_ids         │       │ group_id (FK)    │──────────────▶│
│ group_ids        │       │ priority_id (FK) │      ┌────────┴─────────┐
│ active           │       │ created_at       │      │  groups_users     │
│ last_login       │       │ updated_at       │      ├──────────────────┤
└──────────────────┘       │ close_at         │      │ user_id (FK)     │
                           │ escalation_at    │      │ group_id (FK)    │
                           │ first_response_at│      │ access           │
                           └──────────────────┘      └──────────────────┘

┌──────────────────┐       ┌──────────────────┐
│  ticket_articles  │       │     slas          │
├──────────────────┤       ├──────────────────┤
│ id (PK)          │       │ id (PK)          │
│ ticket_id (FK)   │       │ name             │
│ type_id          │       │ first_response   │
│ sender_id        │       │ update_time      │
│ from             │       │ solution_time    │
│ to               │       │ calendar_id      │
│ cc               │       │ condition        │
│ subject          │       │ active           │
│ body             │       └──────────────────┘
│ content_type     │
│ internal (bool)  │  ◀── Internal notes flag
│ created_at       │
└──────────────────┘
```

### 5.2 Data Retention

| Data Type              | Retention Period | Action After Expiry  |
|------------------------|------------------|----------------------|
| Tickets & Articles     | 15 months        | Archived to GCS      |
| Attachments            | 15 months        | Deleted after ticket archived |
| User Accounts          | Indefinite       | Deactivated, not deleted |
| Audit Logs             | 15 months        | Archived             |
| Elasticsearch Indices  | 15 months        | Rotated via ILM      |
| Database Backups       | 30 days          | Auto-deleted         |

---

## 6. Security Architecture

```
┌──────────────────────────────────────────────────┐
│                 SECURITY LAYERS                   │
│                                                   │
│  ┌─────────────────────────────────────────────┐ │
│  │ Layer 1: Network Security                    │ │
│  │  • VPC with private subnets                  │ │
│  │  • Cloud Armor WAF (optional)                │ │
│  │  • Firewall rules (deny-all default)         │ │
│  └─────────────────────────────────────────────┘ │
│                                                   │
│  ┌─────────────────────────────────────────────┐ │
│  │ Layer 2: Transport Security                  │ │
│  │  • TLS 1.3 (Google-managed cert)             │ │
│  │  • HTTPS-only access                         │ │
│  │  • Encrypted DB connections (SSL)            │ │
│  └─────────────────────────────────────────────┘ │
│                                                   │
│  ┌─────────────────────────────────────────────┐ │
│  │ Layer 3: Application Security                │ │
│  │  • bcrypt password hashing                   │ │
│  │  • Session management via Redis              │ │
│  │  • CSRF protection (Rails built-in)          │ │
│  │  • Rate limiting on login                    │ │
│  └─────────────────────────────────────────────┘ │
│                                                   │
│  ┌─────────────────────────────────────────────┐ │
│  │ Layer 4: Data Security                       │ │
│  │  • Encryption at rest (GCP default AES-256)  │ │
│  │  • Secret Manager for credentials            │ │
│  │  • Principle of least privilege (IAM)        │ │
│  └─────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────┘
```

---

## 7. Availability & Disaster Recovery

| Aspect                  | Strategy                                            |
|-------------------------|-----------------------------------------------------|
| Application Tier        | Single GCE instance (sufficient for 1000 tix/mo)   |
| Database                | Cloud SQL with automated daily backups, PITR 7 days |
| Redis                   | Memorystore Basic tier (auto-restart on failure)    |
| Elasticsearch           | Single node with daily snapshot to GCS              |
| Attachment Storage      | GCS (11 nines durability)                           |
| RTO (Recovery Time)     | < 2 hours                                           |
| RPO (Recovery Point)    | < 1 hour (DB) / < 24 hours (ES index rebuild)      |
| Failover                | Manual VM restart / Cloud SQL auto-failover         |

---

## 8. Deployment Architecture

```
┌────────────────────────────────────────────────────────────┐
│                   DEPLOYMENT PIPELINE                       │
│                                                             │
│  ┌──────────┐    ┌──────────────┐    ┌──────────────────┐  │
│  │ Terraform │───▶│ GCP Resources │───▶│ Docker Compose   │  │
│  │ (IaC)    │    │ Provisioned   │    │ Deployment       │  │
│  └──────────┘    └──────────────┘    └────────┬─────────┘  │
│                                               │             │
│                      ┌────────────────────────┤             │
│                      ▼                        ▼             │
│            ┌──────────────────┐    ┌──────────────────┐     │
│            │ Zammad Container │    │ Elasticsearch    │     │
│            │ + Nginx          │    │ Container        │     │
│            │ + Sidekiq        │    │                  │     │
│            └──────────────────┘    └──────────────────┘     │
│                                                             │
└────────────────────────────────────────────────────────────┘
```

### Docker Compose Services

| Service         | Image                      | Ports  | Depends On       |
|-----------------|----------------------------|--------|------------------|
| zammad-railsserver | zammad/zammad-docker-compose | 3000 | postgresql, redis, elasticsearch |
| zammad-websocket | zammad/zammad-docker-compose | 6042 | zammad-railsserver |
| zammad-scheduler | zammad/zammad-docker-compose | -    | zammad-railsserver |
| zammad-nginx     | zammad/zammad-docker-compose | 8080 | zammad-railsserver |
| elasticsearch    | elasticsearch:8.x           | 9200 | -                |

> **Note:** PostgreSQL and Redis are managed services (Cloud SQL and Memorystore), not containerized.

---

## 9. Integration Points

| Integration          | Protocol / Method      | Direction        | Purpose                     |
|----------------------|------------------------|------------------|-----------------------------|
| M365 Mailbox (Inbound)  | Microsoft Graph API / IMAP | Inbound    | Read incoming emails        |
| M365 SMTP (Outbound)    | SMTP (port 587, TLS)      | Outbound   | Send replies, notifications |
| Cloud Scheduler → Function | HTTP trigger            | Internal   | Bi-monthly report trigger   |
| Cloud Function → Zammad API | REST API (HTTPS)       | Internal   | Fetch analytics data        |
| Cloud Function → M365 SMTP  | SMTP                    | Outbound   | Email bi-monthly report     |

---

*End of Architecture Design Document*
