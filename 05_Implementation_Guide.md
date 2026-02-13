# Implementation Guide — Auro Group ITSM Solution

| Document             | Version | Date       | Author                   |
|----------------------|---------|------------|--------------------------|
| Implementation Guide | 1.0     | 2026-02-13 | Solution Architecture Team |

---

## 1. Implementation Overview

### 1.1 Project Summary

| Item                   | Detail                                          |
|------------------------|-------------------------------------------------------|
| Project Name           | Auro Group ITSM Platform                             |
| Objective              | Replace Freshdesk with Zammad (open-source) on GCP   |
| Platform               | Zammad Community Edition 6.x                         |
| Cloud                  | Google Cloud Platform (asia-south1)                  |
| Domain                 | https://helpdesk.aurogroup.com                       |
| Email Integration      | Microsoft 365 (Exchange Online)                      |
| Target Users           | ~300 internal end users + 15+ consultants            |
| Expected Volume        | ~1,000 tickets/month                                 |

### 1.2 Implementation Timeline

| Phase | Name                     | Duration | Weeks    | Key Activities                                     |
|-------|--------------------------|----------|----------|-----------------------------------------------------|
| 1     | Infrastructure Setup     | 1 week   | Week 1   | GCP, VPC, VMs, Cloud SQL, Redis, DNS, SSL           |
| 2     | Zammad Deployment        | 1 week   | Week 2   | Docker, Zammad install, Elasticsearch, Nginx        |
| 3     | Email Integration        | 1 week   | Week 3   | M365 Azure AD App, inbound/outbound email config    |
| 4     | System Configuration     | 1 week   | Week 4   | Triggers, SLAs, groups, roles, ticket numbering     |
| 5     | Reports & Automation     | 1 week   | Week 5   | Cloud Function, bi-monthly reports, data retention  |
| 6     | UAT & Training           | 1 week   | Week 6   | Consultant training, Super Admin training, UAT      |
| 7     | Go-Live & Hypercare      | 2 weeks  | Week 7–8 | Production cutover, Freshdesk migration, monitoring |

**Total Duration: 8 weeks (2 months)**

### 1.3 RACI Matrix

| Activity                  | Solution Architect | Super Admin (Ganesh) | IT Team | Consultants |
|---------------------------|-------------------|----------------------|---------|-------------|
| GCP Infra Provisioning    | R, A              | I                    | C       | -           |
| Zammad Installation       | R, A              | I                    | C       | -           |
| M365 App Registration     | C                 | R, A                 | C       | -           |
| Email Channel Config      | R, A              | C                    | I       | -           |
| Groups & User Setup       | C                 | R, A                 | -       | I           |
| SLA & Trigger Config      | R                 | A                    | -       | C           |
| Bi-Monthly Report Setup   | R, A              | C                    | -       | -           |
| UAT Testing               | C                 | A                    | -       | R           |
| Go-Live Decision          | C                 | A                    | C       | I           |
| Freshdesk Data Migration  | R                 | A                    | C       | -           |

> R = Responsible, A = Accountable, C = Consulted, I = Informed

---

## 2. Phase 1: GCP Infrastructure Setup (Week 1)

### 2.1 Prerequisites

| # | Prerequisite                              | Owner         | Status |
|---|-------------------------------------------|---------------|--------|
| 1 | GCP Project created                       | Super Admin   | ☐      |
| 2 | Billing account linked                    | Super Admin   | ☐      |
| 3 | Required GCP APIs enabled (see 2.2)       | Solution Arch | ☐      |
| 4 | Domain `helpdesk.aurogroup.com` available | Super Admin   | ☐      |
| 5 | M365 Global Admin access for App Reg.     | Super Admin   | ☐      |
| 6 | Consultant email IDs collected            | Super Admin   | ☐      |

### 2.2 GCP APIs to Enable

```bash
gcloud services enable compute.googleapis.com \
    sqladmin.googleapis.com \
    redis.googleapis.com \
    cloudfunctions.googleapis.com \
    cloudscheduler.googleapis.com \
    secretmanager.googleapis.com \
    dns.googleapis.com \
    monitoring.googleapis.com \
    logging.googleapis.com \
    certificatemanager.googleapis.com \
    vpcaccess.googleapis.com
```

### 2.3 Step-by-Step Infrastructure Setup

#### Step 1: Create VPC Network

```bash
# Create custom VPC
gcloud compute networks create zammad-vpc \
    --subnet-mode=custom \
    --project=aurogroup-itsm

# Create application subnet
gcloud compute networks subnets create app-subnet \
    --network=zammad-vpc \
    --region=asia-south1 \
    --range=10.0.1.0/24

# Create data subnet
gcloud compute networks subnets create data-subnet \
    --network=zammad-vpc \
    --region=asia-south1 \
    --range=10.0.2.0/24
```

#### Step 2: Configure Firewall Rules

```bash
# Allow HTTPS from internet to load balancer
gcloud compute firewall-rules create allow-https-ingress \
    --network=zammad-vpc \
    --allow=tcp:443 \
    --source-ranges=0.0.0.0/0 \
    --target-tags=https-server

# Allow load balancer health checks
gcloud compute firewall-rules create allow-health-checks \
    --network=zammad-vpc \
    --allow=tcp:8080 \
    --source-ranges=130.211.0.0/22,35.191.0.0/16 \
    --target-tags=zammad-app

# Allow app to data tier
gcloud compute firewall-rules create allow-app-to-data \
    --network=zammad-vpc \
    --allow=tcp:5432,tcp:6379,tcp:9200 \
    --source-tags=zammad-app \
    --target-tags=data-tier

# Deny all other ingress
gcloud compute firewall-rules create deny-all-ingress \
    --network=zammad-vpc \
    --action=DENY \
    --rules=all \
    --source-ranges=0.0.0.0/0 \
    --priority=65534
```

#### Step 3: Provision Cloud SQL (PostgreSQL)

```bash
gcloud sql instances create zammad-postgres \
    --database-version=POSTGRES_15 \
    --tier=db-custom-2-8192 \
    --region=asia-south1 \
    --network=zammad-vpc \
    --no-assign-ip \
    --storage-type=SSD \
    --storage-size=100GB \
    --backup-start-time=20:30 \
    --enable-point-in-time-recovery \
    --maintenance-window-day=SUN \
    --maintenance-window-hour=4 \
    --deletion-protection

# Create database and user
gcloud sql databases create zammad_production \
    --instance=zammad-postgres

gcloud sql users create zammad \
    --instance=zammad-postgres \
    --password="$(openssl rand -base64 32)"
```

> **Important:** Save the generated password in GCP Secret Manager immediately.

#### Step 4: Provision Memorystore (Redis)

```bash
gcloud redis instances create zammad-redis \
    --size=1 \
    --region=asia-south1 \
    --zone=asia-south1-a \
    --network=zammad-vpc \
    --redis-version=redis_7_0 \
    --tier=basic
```

#### Step 5: Create GCE Instances

```bash
# Zammad Application Server
gcloud compute instances create zammad-app-01 \
    --zone=asia-south1-a \
    --machine-type=e2-standard-4 \
    --subnet=app-subnet \
    --no-address \
    --image-family=ubuntu-2204-lts \
    --image-project=ubuntu-os-cloud \
    --boot-disk-size=50GB \
    --boot-disk-type=pd-ssd \
    --tags=zammad-app,allow-health-check \
    --metadata=enable-oslogin=TRUE

# Elasticsearch Server
gcloud compute instances create zammad-es-01 \
    --zone=asia-south1-a \
    --machine-type=e2-standard-2 \
    --subnet=data-subnet \
    --no-address \
    --image-family=ubuntu-2204-lts \
    --image-project=ubuntu-os-cloud \
    --boot-disk-size=100GB \
    --boot-disk-type=pd-ssd \
    --tags=data-tier,elasticsearch \
    --metadata=enable-oslogin=TRUE
```

#### Step 6: Configure Cloud DNS

```bash
# Create DNS zone (if not existing)
gcloud dns managed-zones create aurogroup-zone \
    --dns-name=aurogroup.com. \
    --description="Auro Group DNS zone"

# Reserve static IP for load balancer
gcloud compute addresses create helpdesk-ip \
    --global

# Add A record
gcloud dns record-sets create helpdesk.aurogroup.com. \
    --zone=aurogroup-zone \
    --type=A \
    --ttl=300 \
    --rrdatas=$(gcloud compute addresses describe helpdesk-ip --global --format="value(address)")
```

#### Step 7: Create SSL Certificate

```bash
gcloud compute ssl-certificates create helpdesk-ssl \
    --domains=helpdesk.aurogroup.com \
    --global
```

#### Step 8: Store Secrets

```bash
# Store database password
echo -n "YOUR_DB_PASSWORD" | gcloud secrets create zammad-db-password \
    --data-file=-

# Store M365 SMTP app password (after App Registration in Phase 3)
echo -n "YOUR_SMTP_APP_PASSWORD" | gcloud secrets create smtp-app-password \
    --data-file=-

# Store Zammad API token (after Zammad setup in Phase 2)
echo -n "YOUR_API_TOKEN" | gcloud secrets create zammad-api-token \
    --data-file=-
```

#### Step 9: Create GCS Bucket for Attachments & Archives

```bash
# Create storage bucket for ticket archives and report exports
gcloud storage buckets create gs://aurogroup-itsm-storage \
    --location=asia-south1 \
    --default-storage-class=STANDARD \
    --uniform-bucket-level-access

# Set lifecycle rule to delete archived data after 24 months
cat > /tmp/lifecycle.json <<EOF
{
  "rule": [{
    "action": {"type": "Delete"},
    "condition": {"age": 730}
  }]
}
EOF

gcloud storage buckets update gs://aurogroup-itsm-storage \
    --lifecycle-file=/tmp/lifecycle.json
```

#### Step 10: Create VPC Access Connector (for Cloud Functions)

```bash
# Create the serverless VPC connector subnet
gcloud compute networks subnets create serverless-subnet \
    --network=zammad-vpc \
    --region=asia-south1 \
    --range=10.0.3.0/28

# Create the VPC Access Connector
gcloud compute networks vpc-access connectors create zammad-vpc-connector \
    --region=asia-south1 \
    --subnet=serverless-subnet \
    --min-instances=2 \
    --max-instances=3
```

---

## 3. Phase 2: Zammad Deployment (Week 2)

### 3.1 Install Docker on Application Server

```bash
# SSH into zammad-app-01
gcloud compute ssh zammad-app-01 --zone=asia-south1-a

# Install Docker
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER

# Install Docker Compose
sudo curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose

# Verify
docker --version
docker-compose --version
```

### 3.2 Install Elasticsearch

```bash
# SSH into zammad-es-01
gcloud compute ssh zammad-es-01 --zone=asia-south1-a

# Install Elasticsearch 8.x
wget https://artifacts.elastic.co/downloads/elasticsearch/elasticsearch-8.14.0-amd64.deb
sudo dpkg -i elasticsearch-8.14.0-amd64.deb

# Configure for Zammad
sudo tee /etc/elasticsearch/elasticsearch.yml > /dev/null <<EOF
cluster.name: zammad
network.host: 0.0.0.0
http.port: 9200
discovery.type: single-node
xpack.security.enabled: false
http.max_content_length: 400mb
indices.query.bool.max_clause_count: 2000
EOF

# Install Zammad attachment plugin
sudo /usr/share/elasticsearch/bin/elasticsearch-plugin install ingest-attachment

# Start and enable
sudo systemctl enable elasticsearch
sudo systemctl start elasticsearch

# Verify
curl http://localhost:9200
```

### 3.3 Deploy Zammad via Docker Compose

```bash
# SSH into zammad-app-01
gcloud compute ssh zammad-app-01 --zone=asia-south1-a

# Clone Zammad Docker repo
git clone https://github.com/zammad/zammad-docker-compose.git
cd zammad-docker-compose

# Create .env file with external services
cat > .env <<EOF
POSTGRESQL_HOST=<CLOUD_SQL_PRIVATE_IP>
POSTGRESQL_PORT=5432
POSTGRESQL_USER=zammad
POSTGRESQL_PASS=<DB_PASSWORD_FROM_SECRET_MANAGER>
POSTGRESQL_DB=zammad_production
REDIS_URL=redis://<MEMORYSTORE_IP>:6379
ELASTICSEARCH_HOST=http://<ES_PRIVATE_IP>:9200
ZAMMAD_RAILSSERVER_HOST=0.0.0.0
ZAMMAD_HTTP_TYPE=https
ZAMMAD_FQDN=helpdesk.aurogroup.com
EOF

# Modify docker-compose to remove bundled PG, Redis, ES
# (Use external managed services instead)
# Edit docker-compose.yml to comment out postgresql, redis, elasticsearch services

# Start Zammad
docker-compose up -d

# Verify all containers are running
docker-compose ps
```

### 3.4 Configure Load Balancer

```bash
# Create health check
gcloud compute health-checks create http zammad-health-check \
    --port=8080 \
    --request-path=/api/v1/monitoring/health_check

# Create backend service
gcloud compute backend-services create zammad-backend \
    --protocol=HTTP \
    --port-name=http \
    --health-checks=zammad-health-check \
    --global

# Create instance group
gcloud compute instance-groups unmanaged create zammad-group \
    --zone=asia-south1-a

gcloud compute instance-groups unmanaged add-instances zammad-group \
    --instances=zammad-app-01 \
    --zone=asia-south1-a

gcloud compute instance-groups unmanaged set-named-ports zammad-group \
    --named-ports=http:8080 \
    --zone=asia-south1-a

# Add instance group to backend service
gcloud compute backend-services add-backend zammad-backend \
    --instance-group=zammad-group \
    --instance-group-zone=asia-south1-a \
    --global

# Create URL map
gcloud compute url-maps create zammad-url-map \
    --default-service=zammad-backend

# Create HTTPS proxy
gcloud compute target-https-proxies create zammad-https-proxy \
    --url-map=zammad-url-map \
    --ssl-certificates=helpdesk-ssl

# Create forwarding rule
gcloud compute forwarding-rules create zammad-https-rule \
    --global \
    --target-https-proxy=zammad-https-proxy \
    --ports=443 \
    --address=helpdesk-ip

# HTTP → HTTPS redirect
gcloud compute url-maps import zammad-http-redirect --source=- <<EOF
name: zammad-http-redirect
defaultUrlRedirect:
  httpsRedirect: true
  redirectResponseCode: MOVED_PERMANENTLY_DEFAULT
EOF

gcloud compute target-http-proxies create zammad-http-proxy \
    --url-map=zammad-http-redirect

gcloud compute forwarding-rules create zammad-http-rule \
    --global \
    --target-http-proxy=zammad-http-proxy \
    --ports=80 \
    --address=helpdesk-ip
```

### 3.5 Initial Zammad Setup

1. Navigate to `https://helpdesk.aurogroup.com`
2. Complete the setup wizard:
   - **Admin Account:** Create the Super Admin account
   - **Organization:** Auro Group
   - **Logo:** Upload Auro Group logo
   - **Outbound Email:** Configure SMTP (Phase 3)
   - **Inbound Email:** Configure M365 (Phase 3)

---

## 4. Phase 3: Email Integration (Week 3)

### 4.1 Azure AD Application Registration

1. Sign in to [Azure Portal](https://portal.azure.com) → Azure Active Directory
2. Navigate to **App registrations** → **New registration**

| Setting                  | Value                                   |
|--------------------------|-----------------------------------------|
| Name                     | Zammad-ITSM-Email-Integration           |
| Supported account types  | Accounts in this org directory only      |
| Redirect URI             | Web: `https://helpdesk.aurogroup.com`   |

3. Under **API permissions**, add:
   - `Mail.ReadWrite` (Application)
   - `Mail.Send` (Application)
   - `User.Read` (Delegated)
4. Click **Grant admin consent for Auro Group**
5. Under **Certificates & secrets** → **New client secret**
   - Store in GCP Secret Manager

### 4.2 Configure Zammad Email Channel

**In Zammad Admin Panel:**

1. Navigate to **Channels → Microsoft 365**
2. Click **Connect Microsoft 365 Mailbox**
3. Enter:
   - **Tenant ID:** (from Azure AD)
   - **Client ID:** (from App Registration)
   - **Client Secret:** (from Secret Manager)
   - **Shared Mailbox:** Helpdesk@aurogroup.com
4. Test connection → Confirm

**If using IMAP fallback:**

1. Navigate to **Channels → Email → New**
2. Configure:
   - **Inbound:** IMAP, `outlook.office365.com`, port 993, TLS
   - **Outbound:** SMTP, `smtp.office365.com`, port 587, STARTTLS
   - **User:** `Helpdesk@aurogroup.com`

---

## 5. Phase 4: System Configuration (Week 4)

### 5.1 Configuration Checklist

| # | Configuration Item                  | Admin Path                        | Status |
|---|-------------------------------------|-----------------------------------|--------|
| 1 | Ticket number format (TXXXXX-YY)   | Settings → Ticket → Number        | ☐      |
| 2 | Create Consultant Role              | Manage → Roles                    | ☐      |
| 3 | Create Parent Groups (Func/Tech)    | Manage → Groups                   | ☐      |
| 4 | Create Subgroups (FI, MM, ABAP...)  | Manage → Groups                   | ☐      |
| 5 | Create Consultant Accounts          | Manage → Users                    | ☐      |
| 6 | Assign Consultants to Groups        | Manage → Users → Edit → Groups   | ☐      |
| 7 | Configure Business Calendar         | Manage → Calendars                | ☐      |
| 8 | Configure SLA (24h first response)  | Manage → SLAs                     | ☐      |
| 9 | Create Auto-Ack Trigger             | Manage → Triggers                 | ☐      |
| 10| Create First-Response Assign Trigger| Manage → Triggers                 | ☐      |
| 11| Create Escalation Alert Trigger     | Manage → Triggers                 | ☐      |
| 12| Set Ticket States                   | Manage → Ticket States            | ☐      |
| 13| Set Ticket Priorities               | Manage → Ticket Priorities        | ☐      |
| 14| Enable WebSocket                    | Settings → System → WebSocket     | ☐      |
| 15| Set Organization Name               | Settings → System → Organization  | ☐      |

### 5.2 Custom Ticket Number Deployment

The custom `TXXXXX-YY` ticket number format requires deploying a Ruby initializer into the Zammad container:

```bash
# Create the custom initializer file on the host
cat > /tmp/custom_ticket_number.rb <<'RUBY'
module CustomTicketNumber
  def self.generate
    current_year = Time.zone.now.strftime('%y')
    counter_key = "ticket_number_counter_#{current_year}"
    counter = Setting.get(counter_key) || 0
    counter += 1
    Setting.set(counter_key, counter)
    "T#{counter.to_s.rjust(5, '0')}-#{current_year}"
  end
end
RUBY

# Copy into the Zammad container
docker cp /tmp/custom_ticket_number.rb \
  zammad-railsserver:/opt/zammad/config/initializers/custom_ticket_number.rb

# Restart the Rails server to load the initializer
docker-compose restart zammad-railsserver
```

> **Verify:** Create a test ticket via email and confirm the generated ID follows `TXXXXX-YY` format.

### 5.3 Group Creation Order

```
1. Functional Consultants (Parent)
   ├─ FI
   ├─ TRM
   ├─ MM
   ├─ SD
   ├─ PP-QM
   ├─ REFX
   ├─ HCM
   └─ SuccessFactors

2. Technical Consultants (Parent)
   ├─ ABAP
   ├─ Basis
   ├─ SAC
   └─ CPI
```

### 5.3 User Account Creation

| # | Full Name          | Login            | Role       | Groups                   |
|---|--------------------|------------------|------------|--------------------------|
| 1 | Super Admin        | admin            | Admin      | All                      |
| 2 | Venkata SubbaRao   | venkata.s        | Agent      | FI, TRM                  |
| 3 | Manoj              | manoj            | Agent      | FI, TRM                  |
| 4 | Arun               | arun             | Agent      | MM, SD                   |
| 5 | Rohini             | rohini           | Agent      | MM                       |
| 6 | Hasith             | hasith           | Agent      | MM                       |
| 7 | Sunil              | sunil            | Agent      | SD                       |
| 8 | Ibrahim            | ibrahim          | Agent      | REFX                     |
| 9 | Hackett            | hackett          | Agent      | HCM, SuccessFactors      |
| 10| Pranathi           | pranathi         | Agent      | ABAP                     |
| 11| Phanish            | phanish          | Agent      | ABAP                     |
| 12| Sai Krishna        | sai.krishna      | Agent      | Basis                    |
| 13| Jaya Vamsi Ganesh  | jaya.vamsi       | Agent      | SAC                      |
| 14| RaghuBabu          | raghu.babu       | Agent      | CPI                      |

> **Note:** Email IDs for each consultant to be provided by Super Admin. Passwords will be set during account creation and communicated securely.

---

## 6. Phase 5: Reports & Automation (Week 5)

### 6.1 Deploy Cloud Function for Bi-Monthly Reports

```bash
# Create the function directory
mkdir -p cloud-functions/bimonthly-report
cd cloud-functions/bimonthly-report

# Create main.py and requirements.txt (see Technical Design doc)
# ... (copy code from 04_Technical_Design.md Section 5)

# Deploy
gcloud functions deploy itsm-bimonthly-report \
    --gen2 \
    --runtime=python312 \
    --region=asia-south1 \
    --source=. \
    --entry-point=generate_report \
    --trigger-http \
    --no-allow-unauthenticated \
    --service-account=report-generator@aurogroup-itsm.iam.gserviceaccount.com \
    --set-env-vars=ZAMMAD_URL=https://helpdesk.aurogroup.com \
    --vpc-connector=zammad-vpc-connector \
    --egress-settings=private-ranges-only
```

### 6.2 Create Cloud Scheduler Job

```bash
gcloud scheduler jobs create http itsm-bimonthly-report-trigger \
    --schedule="0 9 1,15 * *" \
    --time-zone="Asia/Kolkata" \
    --uri="https://CLOUD_FUNCTION_URL" \
    --http-method=POST \
    --message-body='{"recipient": "vamsiganesh.k@aurogroup.com"}' \
    --oidc-service-account-email=scheduler-sa@aurogroup-itsm.iam.gserviceaccount.com \
    --location=asia-south1
```

### 6.3 Data Retention Cron

```bash
# Add to Zammad crontab (inside Docker container)
docker exec -it zammad-railsserver bash
echo "0 3 1 * * cd /opt/zammad && bundle exec rake zammad:archive_old_tickets" | crontab -
```

---

## 7. Phase 6: UAT & Training (Week 6)

### 7.1 UAT Test Cases

| TC# | Test Case                                          | Expected Result                              | Status |
|-----|----------------------------------------------------|----------------------------------------------|--------|
| 01  | Send email to Helpdesk@aurogroup.com               | Ticket created with ID TXXXXX-YY             | ☐      |
| 02  | Verify auto-acknowledgment email received          | Email with ticket ID in subject and body      | ☐      |
| 03  | Reply to acknowledgment email                       | Reply threaded to existing ticket            | ☐      |
| 04  | Consultant logs into web UI                         | Dashboard with open tickets visible          | ☐      |
| 05  | Consultant replies to ticket → auto-assigned        | Ticket owner updated to responding consultant | ☐      |
| 06  | End user receives consultant reply via email        | Email from Helpdesk@aurogroup.com            | ☐      |
| 07  | Change ticket status to each status                 | Status correctly updated                      | ☐      |
| 08  | Set ticket priority                                 | Priority saved and displayed                  | ☐      |
| 09  | Add internal note (not sent)                        | Note visible to consultants only             | ☐      |
| 10  | Add internal note → click "Send to User"            | Note emailed to end user                     | ☐      |
| 11  | No response in 24 business hours → escalation       | Super Admin receives escalation email        | ☐      |
| 12  | Escalation skips weekends                           | SLA timer pauses on Saturday/Sunday          | ☐      |
| 13  | Super Admin assigns/reassigns ticket                | Ticket owner changes, notification sent      | ☐      |
| 14  | Super Admin merges duplicate tickets                | Tickets merged, history preserved            | ☐      |
| 15  | Super Admin views analytics dashboard               | All KPIs displayed correctly                  | ☐      |
| 16  | Export tickets as CSV                                | File downloads with correct data             | ☐      |
| 17  | Export as PDF                                        | Formatted PDF report generated               | ☐      |
| 18  | Export as Excel                                      | XLSX file with correct data                  | ☐      |
| 19  | Super Admin adds new consultant                     | Account created, can log in                  | ☐      |
| 20  | Super Admin adds consultant to subgroup             | Consultant sees subgroup tickets             | ☐      |
| 21  | Super Admin removes consultant from subgroup        | Consultant no longer sees subgroup tickets   | ☐      |
| 22  | New email with same subject (but no ticket ID)      | NEW ticket created (separate from existing)  | ☐      |
| 23  | Mobile browser access                                | UI responsive and functional                 | ☐      |
| 24  | Bi-monthly report triggered manually                | PDF and Excel emailed to Super Admin         | ☐      |
| 25  | Real-time dashboard updates                          | Dashboard reflects changes without refresh   | ☐      |

### 7.2 Training Schedule

| Session | Audience          | Duration | Topics                                                     |
|---------|-------------------|----------|------------------------------------------------------------|
| 1       | Super Admin       | 2 hours  | Full system administration, user/group mgmt, analytics     |
| 2       | All Consultants   | 1.5 hours| Login, ticket management, reply, notes, status, priority   |
| 3       | All Consultants   | 1 hour   | Hands-on practice with test tickets                        |
| 4       | End Users (opt.)  | 30 min   | Email-based ticketing, what to expect in acknowledgments   |

---

## 8. Phase 7: Go-Live & Hypercare (Weeks 7–8)

### 8.1 Go-Live Checklist

| # | Item                                          | Owner         | Status |
|---|-----------------------------------------------|---------------|--------|
| 1 | All UAT test cases passed                     | Super Admin   | ☐      |
| 2 | DNS propagation confirmed                     | Solution Arch | ☐      |
| 3 | SSL certificate active                        | Solution Arch | ☐      |
| 4 | All consultant accounts created & tested      | Super Admin   | ☐      |
| 5 | Email channel working (inbound + outbound)    | Solution Arch | ☐      |
| 6 | SLA & escalation tested                       | Super Admin   | ☐      |
| 7 | Monitoring alerts configured                  | Solution Arch | ☐      |
| 8 | Backup verified (Cloud SQL + ES snapshot)     | Solution Arch | ☐      |
| 9 | Freshdesk old tickets exported (if needed)    | Super Admin   | ☐      |
| 10| Communication sent to end users               | Super Admin   | ☐      |

### 8.2 Freshdesk Migration Considerations

| Data                   | Migration Approach                              |
|------------------------|-------------------------------------------------|
| Existing open tickets  | Manual re-creation in Zammad (low volume)       |
| Closed ticket history  | Export from Freshdesk as CSV for reference       |
| User/contact list      | Not needed (auto-created from email in Zammad)  |
| Knowledge base         | Not in scope                                    |
| Automations/triggers   | Rebuilt natively in Zammad                      |

### 8.3 Rollback Plan

If critical issues are found within the first 2 weeks:

1. Redirect `Helpdesk@aurogroup.com` rules back to Freshdesk
2. Keep Freshdesk active in parallel during hypercare
3. Document all issues for resolution before re-attempting go-live

### 8.4 Hypercare Support

| Week | Support Level | Response Time |
|------|--------------|---------------|
| Week 7 (Go-Live) | High (daily stand-ups) | < 2 hours |
| Week 8            | Medium (as-needed)     | < 4 hours |
| Week 9+           | BAU (ongoing support)  | Next business day |

---

## 9. Post-Go-Live Operations

| Activity                  | Frequency       | Owner            |
|---------------------------|-----------------|------------------|
| System health check       | Daily (auto)    | Cloud Monitoring |
| Database backup verify    | Weekly          | Super Admin      |
| Elasticsearch snapshot    | Daily (auto)    | Automated        |
| Security patching         | Monthly         | Solution Arch    |
| Zammad version upgrades   | Quarterly       | Solution Arch    |
| Data retention cleanup    | Monthly (auto)  | Automated        |
| Bi-monthly report review  | Twice/month     | Super Admin      |

---

*End of Implementation Guide*
