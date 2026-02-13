# Technical Design Document — Auro Group ITSM Solution

| Document          | Version | Date       | Author                   |
|-------------------|---------|------------|--------------------------|
| Technical Design  | 1.0     | 2026-02-13 | Solution Architecture Team |

---

## 1. Purpose

This document provides the technical specifications, configurations, API integrations, and implementation details for the Auro Group ITSM platform built on Zammad, deployed on GCP.

---

## 2. System Configuration

### 2.1 Zammad Application Configuration

#### 2.1.1 Ticket Number Format

Zammad must be configured to use a custom ticket number generator matching `TXXXXX-YY`.

**Setting:** Admin → Settings → Ticket → Number

```yaml
# Zammad ticket number configuration
ticket_number:
  adapter: "Ticket::Number::Increment"
  checksum: false
  min_size: 5
  prefix: "T"
  suffix: "" # Year suffix applied via custom hook
```

**Custom Year Suffix Implementation:**

Since Zammad's built-in increment adapter does not natively append a year suffix, a custom Zammad initializer is required:

```ruby
# config/initializers/custom_ticket_number.rb

module CustomTicketNumber
  def self.generate
    current_year = Time.zone.now.strftime('%y')  # "26" for 2026

    # Get or reset the counter for the current year
    counter_key = "ticket_number_counter_#{current_year}"
    counter = Setting.get(counter_key) || 0
    counter += 1
    Setting.set(counter_key, counter)

    # Format: T00001-26
    "T#{counter.to_s.rjust(5, '0')}-#{current_year}"
  end
end
```

#### 2.1.2 Email Channel Configuration

**Inbound (Microsoft 365 → Zammad):**

| Setting              | Value                                          |
|----------------------|------------------------------------------------|
| Channel Type         | Microsoft 365 (Graph API) or IMAP              |
| Protocol             | Microsoft Graph API (OAuth 2.0) — preferred    |
| Fallback Protocol    | IMAP over TLS (outlook.office365.com:993)      |
| Mailbox Address      | Helpdesk@aurogroup.com                         |
| Polling Interval     | 1 minute (for IMAP); real-time (for Graph API) |
| Folder               | Inbox                                          |
| Download Attachments | Yes                                            |
| Keep on Server       | Yes (for 30 days, then archive)                |

**Outbound (Zammad → Microsoft 365 SMTP):**

| Setting        | Value                                    |
|----------------|------------------------------------------|
| Adapter        | SMTP                                     |
| Host           | smtp.office365.com                       |
| Port           | 587                                      |
| Encryption     | STARTTLS                                 |
| User           | Helpdesk@aurogroup.com                   |
| Authentication | OAuth 2.0 (via Azure AD App Registration)|
| Sender Name    | Auro Group IT Helpdesk                   |
| Sender Address | Helpdesk@aurogroup.com                   |

**Azure AD App Registration (for M365 Integration):**

| Setting                    | Value                                           |
|----------------------------|-------------------------------------------------|
| App Name                   | Zammad-ITSM-Email-Integration                  |
| Supported Account Types    | Single tenant (Auro Group only)                |
| API Permissions            | `Mail.ReadWrite`, `Mail.Send`, `User.Read`     |
| Permission Type            | Application (not delegated)                     |
| Client Secret / Certificate| Stored in GCP Secret Manager                   |
| Token Endpoint             | `https://login.microsoftonline.com/<tenant>/oauth2/v2.0/token` |

---

### 2.2 Trigger & Automation Configuration

#### 2.2.1 Auto-Acknowledgment Trigger

**Zammad Trigger:** Admin → Manage → Trigger

```yaml
trigger_name: "Auto-Acknowledgment on New Ticket"
condition:
  ticket.action: "created"
  ticket.state_id: "new"
execution:
  notification.email:
    recipient: "ticket_customer"
    subject: "[#{ticket.number}] Re: #{ticket.title}"
    body: |
      Dear #{ticket.customer.firstname},

      Thanks for reaching out to us. Your ticket has been raised.

      Ticket Number: #{ticket.number}

      You can reply to this email for any further communication
      regarding this issue. The ticket number [#{ticket.number}]
      has been added to the subject line — please do not remove
      it so we can track your conversation.

      Regards,
      Auro Group IT Helpdesk
```

#### 2.2.2 First-Response Auto-Assignment Trigger

```yaml
trigger_name: "Auto-Assign on First Agent Response"
condition:
  ticket.owner_id: 1  # Unassigned (system user / nobody)
  article.sender_id: "Agent"
  article.type_id: ["email", "note", "web"]
execution:
  ticket.owner_id: "current_user.id"
  ticket.state_id: "open"  # Maps to "In-progress"
```

#### 2.2.3 Escalation SLA Configuration

**SLA Definition:** Admin → Manage → SLAs

```yaml
sla_name: "Standard 24-Hour First Response"
condition:
  ticket.state_id: ["new"]  # Only for new/unresponded tickets
calendar: "Auro Group Business Calendar"
first_response_time: 1440  # 24 hours in minutes (business hours only)
update_time: null           # No update SLA
solution_time: null         # No solution SLA (varies by priority)
```

**Calendar Definition:** Admin → Manage → Calendars

```yaml
calendar_name: "Auro Group Business Calendar"
timezone: "Asia/Kolkata"
business_hours:
  monday:    { active: true, start: "09:00", end: "18:00" }
  tuesday:   { active: true, start: "09:00", end: "18:00" }
  wednesday: { active: true, start: "09:00", end: "18:00" }
  thursday:  { active: true, start: "09:00", end: "18:00" }
  friday:    { active: true, start: "09:00", end: "18:00" }
  saturday:  { active: false }
  sunday:    { active: false }
public_holidays: []  # Add Indian public holidays as needed
```

#### 2.2.4 Escalation Notification Trigger

```yaml
trigger_name: "Escalation Alert to Super Admin"
condition:
  ticket.escalation_at: "has reached"
execution:
  notification.email:
    recipient: "vamsiganesh.k@aurogroup.com"
    subject: "[ESCALATION] Ticket #{ticket.number} - #{ticket.title}"
    body: |
      ESCALATION ALERT

      Ticket #{ticket.number} has breached the 24-hour first response SLA.

      Ticket Details:
        - Number: #{ticket.number}
        - Title: #{ticket.title}
        - Created: #{ticket.created_at}
        - Requester: #{ticket.customer.fullname} (#{ticket.customer.email})
        - Current Status: #{ticket.state.name}
        - Priority: #{ticket.priority.name}
        - Assigned To: #{ticket.owner.fullname || 'Unassigned'}

      Please take immediate action.

      https://helpdesk.aurogroup.com/#ticket/zoom/#{ticket.id}

      Regards,
      Auro Group ITSM (Automated Alert)
```

---

### 2.3 Group & Role Configuration

#### 2.3.1 Roles

| Role Name     | Zammad Role | Permissions                                                        |
|---------------|-------------|--------------------------------------------------------------------|
| Super Admin   | `admin`     | Full access: tickets, users, groups, settings, reports, merge      |
| Consultant    | `agent`     | Ticket CRUD, reply, internal notes, status/priority change         |
| End User      | `customer`  | Auto-created from inbound email; no web UI access                  |

#### 2.3.2 Groups (mapped to subgroups)

```
Functional Consultants (Parent Group)
├── FI          → Members: Venkata SubbaRao, Manoj
├── TRM         → Members: Venkata SubbaRao, Manoj
├── MM          → Members: Arun, Rohini, Hasith
├── SD          → Members: Arun, Sunil
├── PP-QM       → Members: (TBD)
├── REFX        → Members: Ibrahim
├── HCM         → Members: Hackett
└── SuccessFactors → Members: Hackett

Technical Consultants (Parent Group)
├── ABAP        → Members: Pranathi, Phanish
├── Basis       → Members: Sai Krishna
├── SAC         → Members: Jaya Vamsi Ganesh
└── CPI         → Members: RaghuBabu
```

> Each consultant can be a member of multiple groups with `full` access (create, read, update per role).

---

## 3. Infrastructure Configuration

### 3.1 GCE Instance — Zammad Application

```yaml
# Terraform specification
resource "google_compute_instance" "zammad_app" {
  name         = "zammad-app-01"
  machine_type = "e2-standard-4"  # 4 vCPU, 16 GB RAM
  zone         = "asia-south1-a"

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = 50  # GB
      type  = "pd-ssd"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.app_subnet.self_link
    # No external IP — accessed via Load Balancer
  }

  metadata_startup_script = file("scripts/install_zammad.sh")

  tags = ["zammad-app", "allow-health-check"]
}
```

### 3.2 GCE Instance — Elasticsearch

```yaml
resource "google_compute_instance" "elasticsearch" {
  name         = "zammad-es-01"
  machine_type = "e2-standard-2"  # 2 vCPU, 8 GB RAM
  zone         = "asia-south1-a"

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = 100  # GB
      type  = "pd-ssd"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.data_subnet.self_link
  }

  tags = ["elasticsearch"]
}
```

### 3.3 Cloud SQL — PostgreSQL

```yaml
resource "google_sql_database_instance" "zammad_db" {
  name             = "zammad-postgres"
  database_version = "POSTGRES_15"
  region           = "asia-south1"

  settings {
    tier = "db-custom-2-8192"  # 2 vCPU, 8 GB RAM
    disk_size = 100             # GB
    disk_type = "PD_SSD"

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
      start_time                     = "20:30"  # 20:30 UTC = 2:00 AM IST (next day)
      transaction_log_retention_days = 7
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.vpc.self_link
    }

    maintenance_window {
      day  = 7  # Sunday
      hour = 4  # 4 AM UTC = 9:30 AM IST
    }
  }

  deletion_protection = true
}
```

### 3.4 Memorystore — Redis

```yaml
resource "google_redis_instance" "zammad_redis" {
  name               = "zammad-redis"
  tier               = "BASIC"
  memory_size_gb     = 1
  region             = "asia-south1"
  redis_version      = "REDIS_7_0"
  authorized_network = google_compute_network.vpc.self_link
}
```

### 3.5 Cloud Load Balancer

```yaml
# HTTPS Load Balancer with Google-managed SSL cert
resource "google_compute_managed_ssl_certificate" "helpdesk_cert" {
  name = "helpdesk-ssl-cert"
  managed {
    domains = ["helpdesk.aurogroup.com"]
  }
}

resource "google_compute_global_forwarding_rule" "https" {
  name       = "helpdesk-https-rule"
  target     = google_compute_target_https_proxy.default.self_link
  port_range = "443"
  ip_address = google_compute_global_address.helpdesk_ip.address
}
```

---

## 4. Docker Compose Deployment

```yaml
# docker-compose.override.yml (customizations for Auro Group)
version: "3.8"

services:
  zammad-railsserver:
    environment:
      - POSTGRESQL_HOST=<cloud-sql-private-ip>
      - POSTGRESQL_PORT=5432
      - POSTGRESQL_USER=zammad
      - POSTGRESQL_PASS=${DB_PASSWORD}  # From Secret Manager
      - POSTGRESQL_DB=zammad_production
      - REDIS_URL=redis://<memorystore-ip>:6379
      - ELASTICSEARCH_HOST=http://<es-private-ip>:9200
      - RAILS_TRUSTED_PROXIES=10.0.1.0/24
      - ZAMMAD_RAILSSERVER_HOST=0.0.0.0
      - ZAMMAD_RAILSSERVER_PORT=3000
    volumes:
      - zammad-storage:/opt/zammad/storage

  zammad-websocket:
    environment:
      - POSTGRESQL_HOST=<cloud-sql-private-ip>
      - REDIS_URL=redis://<memorystore-ip>:6379

  zammad-scheduler:
    environment:
      - POSTGRESQL_HOST=<cloud-sql-private-ip>
      - REDIS_URL=redis://<memorystore-ip>:6379
      - ELASTICSEARCH_HOST=http://<es-private-ip>:9200

  zammad-nginx:
    ports:
      - "8080:8080"
    environment:
      - NGINX_SERVER_NAME=helpdesk.aurogroup.com

volumes:
  zammad-storage:
    driver: local
```

---

## 5. Bi-Monthly Report — Cloud Function

### 5.1 Cloud Scheduler Job

```yaml
resource "google_cloud_scheduler_job" "bimonthly_report" {
  name        = "itsm-bimonthly-report"
  description = "Trigger bi-monthly ITSM analytics report"
  schedule    = "0 9 1,15 * *"  # 9:00 AM IST on 1st and 15th
  time_zone   = "Asia/Kolkata"

  http_target {
    uri         = google_cloudfunctions2_function.report_gen.url
    http_method = "POST"
    headers = {
      "Content-Type" = "application/json"
    }
    body = base64encode(jsonencode({
      recipient = "vamsiganesh.k@aurogroup.com"
    }))
    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
    }
  }
}
```

### 5.2 Cloud Function (Python 3.12)

```python
# main.py — Bi-Monthly Report Generator

import os
import json
import smtplib
from email.mime.multipart import MIMEMultipart
from email.mime.application import MIMEApplication
from email.mime.text import MIMEText
from datetime import datetime, timedelta
import requests
from openpyxl import Workbook
from weasyprint import HTML
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from io import BytesIO
from google.cloud import secretmanager

# Configuration
ZAMMAD_URL = "https://helpdesk.aurogroup.com"
SMTP_HOST = "smtp.office365.com"
SMTP_PORT = 587
SENDER = "Helpdesk@aurogroup.com"


def get_secret(secret_id):
    """Retrieve secret from GCP Secret Manager."""
    client = secretmanager.SecretManagerServiceClient()
    name = f"projects/aurogroup-itsm/secrets/{secret_id}/versions/latest"
    response = client.access_secret_version(request={"name": name})
    return response.payload.data.decode("UTF-8")


def fetch_analytics(api_token, start_date, end_date):
    """Fetch ticket analytics from Zammad REST API."""
    headers = {"Authorization": f"Token token={api_token}"}

    # Fetch all tickets in the date range
    tickets_url = (
        f"{ZAMMAD_URL}/api/v1/tickets/search?"
        f"query=created_at:[{start_date} TO {end_date}]&limit=2000"
    )
    response = requests.get(tickets_url, headers=headers)
    tickets = response.json()

    # Compute KPIs
    analytics = {
        "period_start": start_date,
        "period_end": end_date,
        "total_created": 0,
        "total_closed": 0,
        "total_reopened": 0,
        "open_backlog": 0,
        "avg_first_response_hours": 0,
        "avg_resolution_hours": 0,
        "sla_compliance_pct": 0,
        "escalated_count": 0,
        "by_status": {},
        "by_group": {},
        "by_priority": {},
        "by_consultant": {},
        "by_day": {},
    }

    # ... (detailed analytics computation logic)
    return analytics


def generate_pdf(analytics):
    """Generate a PDF report with charts and tables."""
    html_content = f"""
    <html>
    <head><style>
        body {{ font-family: Arial, sans-serif; margin: 40px; }}
        h1 {{ color: #1a73e8; }}
        table {{ border-collapse: collapse; width: 100%; margin: 20px 0; }}
        th, td {{ border: 1px solid #ddd; padding: 8px; text-align: left; }}
        th {{ background-color: #1a73e8; color: white; }}
        .kpi-grid {{ display: grid; grid-template-columns: repeat(4, 1fr); gap: 15px; }}
        .kpi-card {{ background: #f8f9fa; border-radius: 8px; padding: 15px;
                     text-align: center; }}
        .kpi-value {{ font-size: 28px; font-weight: bold; color: #1a73e8; }}
        .kpi-label {{ font-size: 12px; color: #666; }}
    </style></head>
    <body>
        <h1>Auro Group ITSM — Bi-Monthly Analytics Report</h1>
        <p>Period: {analytics['period_start']} to {analytics['period_end']}</p>

        <div class="kpi-grid">
            <div class="kpi-card">
                <div class="kpi-value">{analytics['total_created']}</div>
                <div class="kpi-label">Tickets Created</div>
            </div>
            <div class="kpi-card">
                <div class="kpi-value">{analytics['total_closed']}</div>
                <div class="kpi-label">Tickets Closed</div>
            </div>
            <div class="kpi-card">
                <div class="kpi-value">{analytics['avg_first_response_hours']:.1f}h</div>
                <div class="kpi-label">Avg First Response</div>
            </div>
            <div class="kpi-card">
                <div class="kpi-value">{analytics['sla_compliance_pct']:.0f}%</div>
                <div class="kpi-label">SLA Compliance</div>
            </div>
        </div>

        <!-- Additional tables and charts rendered here -->
    </body>
    </html>
    """
    pdf_bytes = HTML(string=html_content).write_pdf()
    return pdf_bytes


def generate_excel(analytics):
    """Generate Excel workbook with analytics data."""
    wb = Workbook()

    # Summary sheet
    ws = wb.active
    ws.title = "Summary"
    ws.append(["Metric", "Value"])
    ws.append(["Period", f"{analytics['period_start']} to {analytics['period_end']}"])
    ws.append(["Total Created", analytics['total_created']])
    ws.append(["Total Closed", analytics['total_closed']])
    ws.append(["Total Reopened", analytics['total_reopened']])
    ws.append(["Open Backlog", analytics['open_backlog']])
    ws.append(["Avg First Response (hrs)", analytics['avg_first_response_hours']])
    ws.append(["Avg Resolution (hrs)", analytics['avg_resolution_hours']])
    ws.append(["SLA Compliance %", analytics['sla_compliance_pct']])
    ws.append(["Escalated Tickets", analytics['escalated_count']])

    # By Status sheet
    ws2 = wb.create_sheet("By Status")
    ws2.append(["Status", "Count"])
    for status, count in analytics['by_status'].items():
        ws2.append([status, count])

    # By Group sheet
    ws3 = wb.create_sheet("By Group")
    ws3.append(["Group", "Count"])
    for group, count in analytics['by_group'].items():
        ws3.append([group, count])

    # By Priority sheet
    ws4 = wb.create_sheet("By Priority")
    ws4.append(["Priority", "Count"])
    for priority, count in analytics['by_priority'].items():
        ws4.append([priority, count])

    # By Consultant sheet
    ws5 = wb.create_sheet("By Consultant")
    ws5.append(["Consultant", "Assigned", "Resolved"])
    for consultant, data in analytics['by_consultant'].items():
        ws5.append([consultant, data.get('assigned', 0), data.get('resolved', 0)])

    buffer = BytesIO()
    wb.save(buffer)
    return buffer.getvalue()


def send_email(recipient, subject, body_text, pdf_bytes, excel_bytes, period_label):
    """Send email with PDF and Excel attachments via M365 SMTP.

    Uses M365 App Password for SMTP authentication.
    Note: If your M365 tenant enforces OAuth-only SMTP, replace
    server.login() with XOAUTH2 using msal library (see Azure docs).
    """
    smtp_user = SENDER
    # Use M365 App Password (generated in Azure AD for the service account)
    # For OAuth2 XOAUTH2 auth, use msal to obtain an access token instead.
    smtp_pass = get_secret("smtp-app-password")

    msg = MIMEMultipart()
    msg["From"] = f"Auro Group IT Helpdesk <{SENDER}>"
    msg["To"] = recipient
    msg["Subject"] = subject

    msg.attach(MIMEText(body_text, "plain"))

    # Attach PDF
    pdf_attachment = MIMEApplication(pdf_bytes, _subtype="pdf")
    pdf_attachment.add_header(
        "Content-Disposition", "attachment",
        filename=f"ITSM_Report_{period_label}.pdf"
    )
    msg.attach(pdf_attachment)

    # Attach Excel
    xlsx_attachment = MIMEApplication(
        excel_bytes,
        _subtype="vnd.openxmlformats-officedocument.spreadsheetml.sheet"
    )
    xlsx_attachment.add_header(
        "Content-Disposition", "attachment",
        filename=f"ITSM_Report_{period_label}.xlsx"
    )
    msg.attach(xlsx_attachment)

    with smtplib.SMTP(SMTP_HOST, SMTP_PORT) as server:
        server.starttls()
        server.login(smtp_user, smtp_pass)
        server.send_message(msg)


def generate_report(request):
    """Cloud Function entry point."""
    request_json = request.get_json(silent=True)
    recipient = request_json.get("recipient", "vamsiganesh.k@aurogroup.com")

    # Determine report period
    today = datetime.now()
    if today.day <= 15:
        start_date = (today.replace(day=1) - timedelta(days=1)).replace(day=16)
        end_date = (today.replace(day=1) - timedelta(days=1))
    else:
        start_date = today.replace(day=1)
        end_date = today.replace(day=15)

    period_label = f"{start_date.strftime('%Y%m%d')}_to_{end_date.strftime('%Y%m%d')}"

    api_token = get_secret("zammad-api-token")
    analytics = fetch_analytics(
        api_token,
        start_date.strftime("%Y-%m-%d"),
        end_date.strftime("%Y-%m-%d")
    )

    pdf_bytes = generate_pdf(analytics)
    excel_bytes = generate_excel(analytics)

    subject = (
        f"Auro Group ITSM — Bi-Monthly Analytics Report "
        f"({start_date.strftime('%d %b')} – {end_date.strftime('%d %b %Y')})"
    )

    body = f"""Dear Admin,

Please find attached the ITSM analytics report for the period {start_date.strftime('%d %b %Y')} to {end_date.strftime('%d %b %Y')}.

Summary Highlights:
  • Total Tickets Created: {analytics['total_created']}
  • Total Tickets Closed: {analytics['total_closed']}
  • Open Backlog: {analytics['open_backlog']}
  • Avg. First Response Time: {analytics['avg_first_response_hours']:.1f} hours
  • Avg. Resolution Time: {analytics['avg_resolution_hours']:.1f} hours
  • SLA Compliance: {analytics['sla_compliance_pct']:.0f}%
  • Escalated Tickets: {analytics['escalated_count']}

Detailed breakdowns by subgroup, priority, and consultant workload are included in the attached PDF and Excel files.

Regards,
Auro Group IT Helpdesk (Automated Report)
"""

    send_email(recipient, subject, body, pdf_bytes, excel_bytes, period_label)

    return json.dumps({"status": "success", "period": period_label}), 200
```

### 5.3 Cloud Function Dependencies

```
# requirements.txt
functions-framework==3.*
requests==2.*
openpyxl==3.*
weasyprint==62.*
matplotlib==3.*
google-cloud-secret-manager==2.*
```

---

## 6. Zammad REST API Reference (Key Endpoints Used)

| Operation              | Method | Endpoint                           | Auth             |
|------------------------|--------|------------------------------------|------------------|
| List tickets           | GET    | `/api/v1/tickets`                  | Token / Session  |
| Search tickets         | GET    | `/api/v1/tickets/search?query=...` | Token / Session  |
| Get ticket detail      | GET    | `/api/v1/tickets/{id}`             | Token / Session  |
| Create ticket          | POST   | `/api/v1/tickets`                  | Token / Session  |
| Update ticket          | PUT    | `/api/v1/tickets/{id}`             | Token / Session  |
| Merge tickets          | PUT    | `/api/v1/ticket_merge/{source}/{target}` | Admin Token |
| List users             | GET    | `/api/v1/users`                    | Admin Token      |
| Create user            | POST   | `/api/v1/users`                    | Admin Token      |
| List groups            | GET    | `/api/v1/groups`                   | Admin Token      |
| Ticket stats           | GET    | `/api/v1/ticket_stats`             | Token / Session  |
| Reporting (overview)   | GET    | `/api/v1/report/tickets`           | Admin Token      |

**Authentication Header:**
```
Authorization: Token token=<your-api-token>
```

---

## 7. Nginx Configuration

```nginx
# /etc/nginx/sites-available/zammad.conf

upstream zammad-railsserver {
    server 127.0.0.1:3000;
}

upstream zammad-websocket {
    server 127.0.0.1:6042;
}

server {
    listen 8080;
    server_name helpdesk.aurogroup.com;

    root /opt/zammad/public;

    access_log /var/log/nginx/zammad.access.log;
    error_log  /var/log/nginx/zammad.error.log;

    client_max_body_size 50M;

    location /ws {
        proxy_pass http://zammad-websocket;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "Upgrade";
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_read_timeout 86400;
    }

    location / {
        try_files $uri @proxy;
    }

    location @proxy {
        proxy_pass http://zammad-railsserver;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_redirect off;
    }
}
```

---

## 8. Monitoring & Alerting

### 8.1 Cloud Monitoring Uptime Checks

| Check Name              | Target                         | Interval | Alerting              |
|-------------------------|--------------------------------|----------|-----------------------|
| Zammad Web UI           | https://helpdesk.aurogroup.com | 1 min    | Email after 3 failures|
| Zammad API Health       | /api/v1/monitoring/health_check| 1 min    | Email after 3 failures|
| Elasticsearch           | :9200/_cluster/health          | 5 min    | Email after 2 failures|

### 8.2 Alert Policies

| Metric                           | Threshold        | Action                      |
|----------------------------------|------------------|-----------------------------|
| CPU Utilization (App VM)         | > 80% for 5 min  | Email `vamsiganesh.k@aurogroup.com` |
| Memory Utilization (App VM)      | > 85% for 5 min  | Email `vamsiganesh.k@aurogroup.com` |
| Disk Utilization (App VM)        | > 80%            | Email `vamsiganesh.k@aurogroup.com` |
| Cloud SQL CPU                    | > 70% for 10 min | Email `vamsiganesh.k@aurogroup.com` |
| Cloud SQL Storage                | > 80%            | Email `vamsiganesh.k@aurogroup.com` |
| Sidekiq Queue Depth              | > 100 jobs       | Email `vamsiganesh.k@aurogroup.com` |
| Elasticsearch Cluster Status     | Yellow/Red       | Email `vamsiganesh.k@aurogroup.com` |
| SSL Certificate Expiry           | < 14 days        | Email `vamsiganesh.k@aurogroup.com` |

---

## 9. Data Retention Implementation

### 9.1 Scheduled Cleanup Job

A Zammad scheduler task runs monthly to archive tickets older than 15 months:

```ruby
# lib/tasks/data_retention.rake

namespace :zammad do
  desc "Archive tickets older than 15 months"
  task archive_old_tickets: :environment do
    cutoff_date = 15.months.ago

    tickets = Ticket.where("updated_at < ?", cutoff_date)
                    .where(state_id: Ticket::State.find_by(name: 'closed').id)

    archived_count = 0
    tickets.find_each do |ticket|
      # Export ticket data (metadata + articles) to GCS bucket
      TicketArchiver.export_to_gcs(ticket)

      # Delete associated attachments from active storage / GCS
      ticket.articles.each do |article|
        article.attachments.each do |attachment|
          Store.remove_item(attachment.id)
        end
      end

      # Mark as archived (soft delete)
      ticket.update!(
        state_id: Ticket::State.find_by(name: 'removed').id,
        note: "Archived on #{Time.zone.now} per 15-month retention policy"
      )
      archived_count += 1
    end

    Rails.logger.info("Archived #{archived_count} tickets older than #{cutoff_date}")
  end
end
```

### 9.2 Elasticsearch Index Lifecycle Management

```json
{
  "policy": {
    "phases": {
      "hot": {
        "actions": {
          "rollover": {
            "max_age": "30d",
            "max_size": "10gb"
          }
        }
      },
      "warm": {
        "min_age": "90d",
        "actions": {
          "shrink": { "number_of_shards": 1 },
          "forcemerge": { "max_num_segments": 1 }
        }
      },
      "delete": {
        "min_age": "460d",
        "actions": { "delete": {} }
      }
    }
  }
}
```

---

*End of Technical Design Document*
