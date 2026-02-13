# Functional Design Document — Auro Group ITSM Solution

| Document          | Version | Date       | Author                   |
|-------------------|---------|------------|--------------------------|
| Functional Design | 1.0     | 2026-02-13 | Solution Architecture Team |

---

## 1. Purpose

This document defines the functional requirements to capabilities mapping for the Auro Group ITSM platform powered by Zammad, replacing Freshdesk.

---

## 2. Actors & Roles

| Actor              | Role ID      | Description                                                                 |
|--------------------|-------------|-----------------------------------------------------------------------------|
| End User           | `customer`  | Internal Auro Group employee (~300 users). Raises tickets via email only.    |
| Consultant         | `agent`     | Functional or Technical consultant. Views/manages assigned tickets via web UI. |
| Super Admin        | `admin`     | Full access to all tickets, analytics, user/group management. Shared login.  |

### 2.1 Consultant Subgroups

**Functional Consultants:**

| Subgroup       | Members                              |
|----------------|--------------------------------------|
| FI             | Venkata SubbaRao, Manoj              |
| TRM            | Venkata SubbaRao, Manoj              |
| MM             | Arun, Rohini, Hasith                 |
| SD             | Arun, Sunil                          |
| PP/QM          | *(To be assigned later)*             |
| REFX           | Ibrahim                              |
| HCM            | Hackett                               |
| SuccessFactors | Hackett                               |

**Technical Consultants:**

| Subgroup | Members              |
|----------|----------------------|
| ABAP     | Pranathi, Phanish    |
| Basis    | Sai Krishna          |
| SAC      | Jaya Vamsi Ganesh    |
| CPI      | RaghuBabu            |

> **Note:** Consultants can belong to multiple subgroups (e.g., Venkata SubbaRao is in both FI and TRM).

---

## 3. Functional Requirements

### 3.1 FR-001: Email-to-Ticket Creation

| Attribute       | Detail                                                                            |
|-----------------|-----------------------------------------------------------------------------------|
| **Trigger**     | End user sends email to `Helpdesk@aurogroup.com` (TO or CC)                      |
| **Input**       | Email with subject, body, attachments, TO/CC recipients                           |
| **Process**     | System polls M365 mailbox → parses email → creates ticket                         |
| **Output**      | New ticket with auto-generated ID format `TXXXXX-YY`                             |
| **Mapping**     | Subject → Title · Body → Description · Attachments → Ticket Attachments · Sender → Requester · CC → Watchers |

**Ticket ID Format:**
- `T` = Fixed prefix
- `XXXXX` = Sequential 5-digit number, zero-padded (00001–99999)
- `YY` = Two-digit year (e.g., 26 for 2026)
- Sequence resets to 00001 each calendar year
- Example: `T00001-26`, `T00002-26`, ..., `T00001-27`

---

### 3.2 FR-002: Auto-Acknowledgment Email

| Attribute       | Detail                                                                            |
|-----------------|-----------------------------------------------------------------------------------|
| **Trigger**     | Ticket is successfully created (FR-001)                                           |
| **Recipients**  | Original sender + all TO/CC recipients from the original email                    |
| **Subject**     | `[TXXXXX-YY] Re: <Original Subject>`                                             |
| **Body**        | See template below                                                                |

**Acknowledgment Email Template:**

```
Subject: [T00001-26] Re: <Original Subject>

Dear <Sender Name>,

Thanks for reaching out to us. Your ticket has been raised.

Ticket Number: T00001-26

You can reply to this email for any further communication regarding this issue.
The ticket number [T00001-26] has been added to the subject line — please do not
remove it so we can track your conversation.

Regards,
Auro Group IT Helpdesk
```

---

### 3.3 FR-003: Email Threading

| Attribute       | Detail                                                                               |
|-----------------|--------------------------------------------------------------------------------------|
| **Mechanism**   | Ticket ID `[TXXXXX-YY]` in the email subject line acts as the threading key         |
| **Inbound**     | Replies containing `[TXXXXX-YY]` in subject are appended as articles to the ticket   |
| **New Subject** | If an end user sends a brand-new email (no ticket ID in subject), a new ticket is created |
| **Outbound**    | All outbound emails from the system include `[TXXXXX-YY]` in the subject            |

---

### 3.4 FR-004: Ticket Broadcast & First-Response Assignment

| Attribute        | Detail                                                                              |
|------------------|--------------------------------------------------------------------------------------|
| **On Creation**  | All consultants (agents) are notified about the new ticket                           |
| **Assignment**   | The first consultant who responds (replies/updates the ticket) is auto-assigned as the owner |
| **Visibility**   | Until assigned, the ticket is visible to all consultants                              |
| **Post-assign**  | After assignment, the ticket remains visible to all but is "owned" by the responding consultant |

---

### 3.5 FR-005: Escalation (24-Hour SLA)

| Attribute          | Detail                                                                         |
|--------------------|--------------------------------------------------------------------------------|
| **SLA Condition**  | No consultant response within 24 business hours                               |
| **Business Hours** | Monday–Friday (weekends excluded)                                              |
| **Escalation Action** | Email notification sent to Super Admin (`vamsiganesh.k@aurogroup.com`)     |
| **Ticket Marking** | Ticket is flagged as "Escalated" in the system                                |
| **Dashboard**      | Escalated tickets appear with a distinct visual indicator                      |

**Business Hours Calendar:**

| Day       | Hours        |
|-----------|-------------|
| Monday    | 09:00–18:00 |
| Tuesday   | 09:00–18:00 |
| Wednesday | 09:00–18:00 |
| Thursday  | 09:00–18:00 |
| Friday    | 09:00–18:00 |
| Saturday  | Excluded    |
| Sunday    | Excluded    |

> **Note:** Please confirm the exact business hours. The above is assumed as 9 AM – 6 PM IST.

---

### 3.6 FR-006: Ticket Statuses & Transitions

| Status                 | Description                                                      | Allowed Transitions To           |
|------------------------|------------------------------------------------------------------|----------------------------------|
| **New**                | Ticket just created, no consultant response yet                  | In-progress, Reassign           |
| **In-progress**        | Consultant actively working on the ticket                        | Awaiting User Response, Completed, Reassign |
| **Awaiting User Response** | Consultant waiting for end user to provide information       | In-progress (on user reply), Completed, Reassign |
| **Completed**          | Issue resolved, ticket closed                                    | Reopened                         |
| **Reopened**           | End user replied after completion, or manually reopened           | In-progress, Reassign           |
| **Reassign**           | Transient state — Super Admin reassigns to another consultant    | New (with new owner)            |

---

### 3.7 FR-007: Priority / Severity

| Priority   | Color Code | Description                             | Target Resolution |
|------------|------------|-----------------------------------------|-------------------|
| **Critical** | 🔴 Red    | System down, business-stopping          | 4 business hours  |
| **High**     | 🟠 Orange | Major feature broken, workaround exists | 8 business hours  |
| **Medium**   | 🟡 Yellow | Minor issue, limited impact             | 24 business hours |
| **Low**      | 🟢 Green  | Cosmetic, informational, enhancement    | 72 business hours |

> Priority is set by the consultant in the ITSM web interface after reviewing the ticket.

---

### 3.8 FR-008: Consultant Web Interface

**Login:** Username and password (local accounts created by Super Admin).

**Dashboard Capabilities per Consultant:**

| Feature                     | Description                                                          |
|-----------------------------|----------------------------------------------------------------------|
| My Tickets                  | Tickets assigned to the logged-in consultant                        |
| All Open Tickets            | All unassigned/open tickets (for first-response claim)              |
| Ticket Detail View          | Full conversation thread, attachments, internal notes               |
| Reply to End User           | Compose reply → sent as email from `Helpdesk@aurogroup.com`        |
| Internal Note               | Add a note visible only to consultants (not emailed)                |
| Send Note to End User       | Button to optionally send an internal note as email to the end user |
| Change Status               | Update ticket status                                                |
| Set Priority                | Set Critical / High / Medium / Low                                  |
| View by Status              | Filter: New, In-progress, Awaiting User Response, Completed, Reopened |
| Mobile Responsive           | Full functionality on phone/tablet browsers                         |

---

### 3.9 FR-009: Super Admin Web Interface

All Consultant capabilities **plus**:

| Feature                     | Description                                                          |
|-----------------------------|----------------------------------------------------------------------|
| All Tickets View            | View every ticket in the system regardless of assignment            |
| Assign / Reassign           | Assign or reassign any ticket to any consultant                     |
| Merge Tickets               | Merge duplicate tickets into a single ticket                        |
| User Management             | Create, edit, deactivate consultant accounts                        |
| Group Management            | Create, edit subgroups; add/remove consultants from subgroups       |
| Real-time Analytics Dashboard | See Section 3.10                                                 |
| Export Data                 | Export ticket lists and reports as CSV, PDF, Excel                   |

---

### 3.10 FR-010: Analytics Dashboard (Super Admin)

**Time-Range Controls:** Year / Month / Week / Day / Real-time

**KPI Metrics:**

| # | Metric                          | Visualization          | Description                                                 |
|---|---------------------------------|------------------------|-------------------------------------------------------------|
| 1 | Tickets Created                 | Line chart + counter   | Number of tickets created in selected period                |
| 2 | Tickets Closed                  | Line chart + counter   | Number of tickets resolved/completed                        |
| 3 | Tickets Reopened                | Line chart + counter   | Number of tickets that were reopened                         |
| 4 | Open Backlog                    | Counter + gauge        | Currently open tickets across all statuses                  |
| 5 | Avg. First Response Time        | Gauge / KPI card       | Average time from creation to first consultant reply        |
| 6 | Avg. Resolution Time            | Gauge / KPI card       | Average time from creation to completion                    |
| 7 | SLA Compliance %                | Donut chart + KPI card | % of tickets meeting SLA targets                            |
| 8 | Escalated Tickets               | Counter + list         | Tickets that breached 24-hour response SLA                  |
| 9 | Tickets by Status               | Stacked bar chart      | Distribution across New/In-progress/Awaiting/Completed/etc. |
| 10| Tickets by Subgroup             | Horizontal bar chart   | Ticket volume per functional/technical subgroup             |
| 11| Consultant Workload             | Heatmap / bar chart    | Tickets per consultant (assigned + resolved)                |
| 12| Tickets by Priority             | Pie / donut chart      | Distribution: Critical / High / Medium / Low                |
| 13| Trend Over Time                 | Multi-line chart       | Created vs Closed vs Reopened over weeks/months             |
| 14| Ticket Aging                    | Histogram              | How long open tickets have been open (buckets)              |
| 15| Top Requesters                  | Table                  | End users creating the most tickets                         |
| 16| First Solution Rate             | KPI card               | % of tickets resolved on first response                     |

**Filters Available:** Status checkboxes, date range, subgroup, consultant, priority, creation channel.

**Export Options:** CSV, PDF, Excel — available for all dashboard views and filtered results.

---

### 3.11 FR-011: Bi-Monthly Analytics Report (Email)

| Attribute        | Detail                                                              |
|------------------|---------------------------------------------------------------------|
| **Frequency**    | Twice per month (1st and 15th of each month at 09:00 AM IST)      |
| **Recipient**    | `vamsiganesh.k@aurogroup.com`                                      |
| **Format**       | Email with PDF and Excel attachments                                |
| **Content**      | Same KPIs as Dashboard (FR-010) for the preceding bi-monthly period |

**Email Template:**

```
Subject: Auro Group ITSM — Bi-Monthly Analytics Report (<Period>)

Dear Admin,

Please find attached the ITSM analytics report for the period
<Start Date> to <End Date>.

Summary Highlights:
  • Total Tickets Created: <N>
  • Total Tickets Closed: <N>
  • Open Backlog: <N>
  • Avg. First Response Time: <X> hours
  • Avg. Resolution Time: <Y> hours
  • SLA Compliance: <Z>%
  • Escalated Tickets: <N>

Detailed breakdowns by subgroup, priority, and consultant workload
are included in the attached PDF and Excel files.

Regards,
Auro Group IT Helpdesk (Automated Report)
```

**Attached Files:**
1. `ITSM_Report_<StartDate>_to_<EndDate>.pdf` — Charts + summary tables
2. `ITSM_Report_<StartDate>_to_<EndDate>.xlsx` — Raw data sheets for each KPI

---

### 3.12 FR-012: Data Retention

| Rule                                  | Detail                          |
|---------------------------------------|---------------------------------|
| Tickets older than 15 months          | Archived (moved to cold storage)|
| Archived tickets searchable?          | No (must be restored first)     |
| User accounts                         | Deactivated, never deleted      |
| Retention enforcement                 | Automated monthly cleanup job   |

---

## 4. Use Case Diagrams

### 4.1 End User Use Cases

```
                    ┌──────────────────────┐
                    │      End User        │
                    └──────────┬───────────┘
                               │
              ┌────────────────┼────────────────┐
              ▼                ▼                ▼
     ┌────────────────┐ ┌───────────────┐ ┌────────────────┐
     │ Send email to  │ │ Reply to      │ │ Receive auto-  │
     │ create ticket  │ │ existing      │ │ acknowledgment │
     │                │ │ ticket thread │ │ email          │
     └────────────────┘ └───────────────┘ └────────────────┘
```

### 4.2 Consultant Use Cases

```
                    ┌──────────────────────┐
                    │     Consultant       │
                    └──────────┬───────────┘
                               │
     ┌──────────┬──────────┬───┴───┬──────────┬──────────┐
     ▼          ▼          ▼       ▼          ▼          ▼
┌─────────┐┌─────────┐┌────────┐┌────────┐┌────────┐┌─────────┐
│ Login   ││ View my ││ Claim  ││ Reply  ││ Add    ││ Change  │
│ to web  ││ tickets ││ ticket ││ to end ││internal││ status/ │
│ UI      ││         ││ (first ││ user   ││ note   ││ priority│
│         ││         ││ reply) ││ (email)││        ││         │
└─────────┘└─────────┘└────────┘└────────┘└────────┘└─────────┘
```

### 4.3 Super Admin Use Cases

```
                    ┌──────────────────────┐
                    │     Super Admin      │
                    └──────────┬───────────┘
                               │
  ┌─────────┬─────────┬────────┼────────┬─────────┬─────────┐
  ▼         ▼         ▼        ▼        ▼         ▼         ▼
┌───────┐┌───────┐┌────────┐┌───────┐┌───────┐┌────────┐┌────────┐
│All    ││Assign/││ Merge  ││Manage ││Manage ││View    ││Export  │
│consul-││Reassi-││ dupl.  ││users  ││groups ││Analyt- ││reports │
│tant   ││gn     ││tickets ││       ││& sub- ││ics     ││CSV/PDF/│
│capab. ││tickets││        ││       ││groups ││dashbd  ││Excel   │
└───────┘└───────┘└────────┘└───────┘└───────┘└────────┘└────────┘
```

---

## 5. Business Rules Summary

| Rule ID | Rule                                                                                          |
|---------|-----------------------------------------------------------------------------------------------|
| BR-001  | Every inbound email to `Helpdesk@aurogroup.com` creates a new ticket unless subject contains an existing ticket ID. |
| BR-002  | Ticket IDs are in format `TXXXXX-YY` and reset yearly.                                       |
| BR-003  | Auto-acknowledgment email is sent on every new ticket creation.                               |
| BR-004  | Ticket assignment is "first-response wins" — no manual triage required.                       |
| BR-005  | A ticket with no consultant response within 24 business hours triggers escalation email.      |
| BR-006  | Business hours are Monday–Friday only; weekends are excluded from SLA timers.                 |
| BR-007  | Consultants can belong to multiple subgroups simultaneously.                                  |
| BR-008  | Internal notes are not sent to end users unless the consultant explicitly clicks "Send to User." |
| BR-009  | Priority is set by the consultant, not the end user.                                          |
| BR-010  | Tickets and data are retained for 15 months, then archived.                                   |
| BR-011  | Bi-monthly analytics report is automatically emailed on the 1st and 15th of each month.       |
| BR-012  | Super Admin credentials are shared among authorized personnel (single account).               |

---

*End of Functional Design Document*
