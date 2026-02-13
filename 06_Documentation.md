# Operations & User Documentation — Auro Group ITSM Solution

| Document       | Version | Date       | Author                   |
|----------------|---------|------------|--------------------------|
| Documentation  | 1.0     | 2026-02-13 | Solution Architecture Team |

---

## Part A: Super Admin Operations Guide

---

### 1. Accessing the System

| Item               | Detail                                    |
|--------------------|-------------------------------------------|
| URL                | https://helpdesk.aurogroup.com            |
| Login              | Username: `admin` / Password: (as set)    |
| Shared Credential  | This account is shared; keep it secure    |

---

### 2. Dashboard Overview

After login, the Super Admin sees the **Overview Dashboard** with real-time metrics.

**Left Sidebar Navigation:**

| Menu Item    | Purpose                                           |
|--------------|---------------------------------------------------|
| Overviews    | Filtered ticket lists (My Tickets, All Open, etc.)|
| Dashboard    | Real-time analytics with charts and KPIs          |
| Search       | Full-text search across all tickets                |
| Manage       | User, group, SLA, trigger, calendar management    |
| Settings     | System-wide settings                               |
| Reporting    | Advanced analytics and export                      |

---

### 3. User Management

#### 3.1 Creating a New Consultant Account

1. Navigate to **Manage → Users → New User**
2. Fill in:
   - **Firstname**, **Lastname**, **Email**
   - **Login:** Unique username (e.g., `firstname.lastname`)
   - **Password:** Set a temporary password
   - **Role:** Select `Agent`
   - **Active:** Check ✓
3. Under **Groups/Permissions:**
   - Assign the consultant to appropriate subgroups (e.g., FI, ABAP)
   - Set permission to `full` for each group
4. Click **Create**
5. Share credentials securely with the consultant

#### 3.2 Deactivating a Consultant

1. Navigate to **Manage → Users**
2. Search for the consultant
3. Click to edit
4. Uncheck **Active**
5. Click **Save**

> The consultant will no longer be able to log in, but their ticket history is preserved.

#### 3.3 Changing Subgroup Membership

1. Navigate to **Manage → Users**
2. Search for and edit the consultant
3. Scroll to **Groups/Permissions**
4. Add or remove group assignments
5. Click **Save**

---

### 4. Group (Subgroup) Management

#### 4.1 Creating a New Subgroup

1. Navigate to **Manage → Groups → New Group**
2. Enter:
   - **Name:** e.g., `PP-QM`
   - **Parent Group:** `Functional Consultants` or `Technical Consultants`
   - **Active:** Check ✓
3. Click **Create**

#### 4.2 Current Group Structure

```
Functional Consultants
├── FI           (Venkata SubbaRao, Manoj)
├── TRM          (Venkata SubbaRao, Manoj)
├── MM           (Arun, Rohini, Hasith)
├── SD           (Arun, Sunil)
├── PP-QM        (TBD)
├── REFX         (Ibrahim)
├── HCM          (Hackett)
└── SuccessFactors (Hackett)

Technical Consultants
├── ABAP         (Pranathi, Phanish)
├── Basis        (Sai Krishna)
├── SAC          (Jaya Vamsi Ganesh)
└── CPI          (RaghuBabu)
```

---

### 5. Ticket Management Operations

#### 5.1 Viewing All Tickets

- **Overview → All Open Tickets:** Shows all unresolved tickets
- **Overview → All Tickets:** Shows all tickets (including completed)
- **Filters:** Status, priority, group, consultant, date range

#### 5.2 Assigning / Reassigning a Ticket

1. Open the ticket
2. In the right sidebar, click the **Owner** field
3. Select the target consultant from the dropdown
4. Click **Update**
5. The consultant receives a notification

#### 5.3 Merging Duplicate Tickets

1. Open the ticket you want to keep (target)
2. Click the **ticket menu** (⋮) → **Merge**
3. Enter the ticket number of the duplicate to merge into this one
4. Confirm the merge
5. The merged ticket's articles are combined, and the duplicate is marked as merged

#### 5.4 Escalation Handling

When you receive an escalation email:
1. Log into https://helpdesk.aurogroup.com
2. The escalated ticket will be highlighted with a red indicator
3. Assign the ticket to an available consultant
4. Or respond to the ticket directly to claim it

---

### 6. Analytics Dashboard

#### 6.1 Accessing Analytics

Navigate to: **Reporting** (left sidebar)

#### 6.2 Available Views

| View            | What It Shows                                          |
|-----------------|--------------------------------------------------------|
| Year            | Annual trends                                          |
| Month           | Monthly ticket volumes and trends                      |
| Week            | Weekly breakdown                                        |
| Day             | Daily ticket activity                                   |
| Real-time       | Live ticket counts, currently open tickets              |

#### 6.3 Metrics Available

- **Ticket Count:** Created, Closed, Backlog, Reopened, First Solution
- **SLA Metrics:** First response time, compliance percentage
- **By Group:** Volume per subgroup (FI, MM, ABAP, etc.)
- **By Consultant:** Workload per agent
- **By Priority:** Distribution of Critical/High/Medium/Low
- **Trends:** Multi-line charts over custom date ranges

#### 6.4 Exporting Reports

1. Apply the desired filters (date range, status, group, etc.)
2. Click **Download Records**
3. Choose format:
   - **CSV:** For spreadsheet analysis
   - **PDF:** For formatted reports
   - **Excel:** For detailed data worksheets
4. File downloads to your local machine

---

### 7. SLA & Calendar Management

#### 7.1 Modifying the SLA

1. Navigate to **Manage → SLAs**
2. Edit "Standard 24-Hour First Response"
3. Adjust:
   - **First Response Time:** (in minutes, business hours)
   - **Conditions:** Which tickets this SLA applies to
4. Click **Save**

#### 7.2 Updating the Business Calendar

1. Navigate to **Manage → Calendars**
2. Edit "Auro Group Business Calendar"
3. Adjust business hours or add public holidays
4. Click **Save**

---

### 8. Bi-Monthly Report

- **Automated delivery:** 1st and 15th of every month at 9:00 AM IST
- **Recipient:** vamsiganesh.k@aurogroup.com
- **Attachments:** PDF (with charts) + Excel (raw data)
- **No action required:** Reports are fully automated

If a report fails to arrive, check:
1. Cloud Scheduler job status in GCP Console
2. Cloud Function logs in Cloud Logging
3. SMTP connectivity to M365

---

### 9. Routine Maintenance Tasks

| Task                      | Frequency | How                                        |
|---------------------------|-----------|--------------------------------------------|
| Verify database backups   | Weekly    | GCP Console → Cloud SQL → Backups tab      |
| Check disk usage          | Weekly    | Cloud Monitoring dashboard                 |
| Review escalated tickets  | Daily     | Overview → Escalated Tickets filter        |
| Add/remove consultants    | As needed | Manage → Users (see Section 3)             |
| Update business calendar  | Annually  | Manage → Calendars (add new year holidays) |
| Review system alerts      | Daily     | Email inbox for monitoring alerts          |

---

## Part B: Consultant User Guide

---

### 1. Getting Started

| Item     | Detail                              |
|----------|-------------------------------------|
| URL      | https://helpdesk.aurogroup.com      |
| Login    | Username and password (provided by Admin) |
| Browser  | Chrome, Firefox, Safari, Edge (latest versions) |
| Mobile   | Works on phone/tablet browsers       |

---

### 2. Your Dashboard

After login, you'll see:

| Section           | What It Shows                                    |
|-------------------|--------------------------------------------------|
| My Assigned       | Tickets assigned to you                          |
| Unassigned        | New tickets waiting for first response           |
| All Open          | All open tickets across the team                 |

---

### 3. Claiming a Ticket (First-Response Assignment)

When a new ticket arrives:
1. You'll receive a **notification** (in-app and/or email)
2. View the ticket in **Unassigned Tickets**
3. **Reply to the ticket** or **add an update**
4. The ticket is automatically assigned to you
5. It moves from "New" to "In-progress"

> **Tip:** The first consultant to respond gets assigned. Be quick!

---

### 4. Working on a Ticket

#### 4.1 Replying to the End User

1. Open the ticket
2. Type your response in the reply box at the bottom
3. Ensure "Email" is selected as the article type
4. Click **Update** (or press `Ctrl+Enter`)
5. Your reply is sent as an email from `Helpdesk@aurogroup.com`

#### 4.2 Adding an Internal Note

1. Open the ticket
2. Switch the article type to **Note** (click the article type selector)
3. Type your internal comment
4. Keep **"Visibility: Internal"** selected
5. Click **Update**
6. This note is visible only to consultants — the end user does NOT receive it

#### 4.3 Sending a Note to the End User

1. Open the ticket
2. Switch the article type to **Note**
3. Type your message
4. Change visibility to **"Public"** OR click the **"Send as Email"** button
5. Click **Update**
6. The note is now emailed to the end user

---

### 5. Changing Ticket Status

| Status                | When to Use                                                |
|-----------------------|------------------------------------------------------------|
| **In-progress**       | You are actively working on this ticket                    |
| **Awaiting User Response** | You've asked the end user a question, waiting for reply |
| **Completed**         | The issue is resolved                                       |

**How to change status:**
1. Open the ticket
2. In the bottom-right, find the **State** dropdown
3. Select the new status
4. Click **Update**

---

### 6. Setting Priority

| Priority     | When                                      |
|-------------|-------------------------------------------|
| 🔴 Critical | System down, business cannot operate      |
| 🟠 High     | Major issue with workaround available     |
| 🟡 Medium   | Minor issue, limited business impact      |
| 🟢 Low      | Cosmetic, enhancement, informational      |

**How to set priority:**
1. Open the ticket
2. In the sidebar, find the **Priority** field
3. Select from: Critical / High / Medium / Low
4. Click **Update**

---

### 7. Quick Reference

| Action                        | How                                            |
|-------------------------------|------------------------------------------------|
| View my tickets               | Left sidebar → My Assigned Tickets             |
| Claim a new ticket            | Open unassigned ticket → Reply                 |
| Reply to end user             | Open ticket → Type reply → Update              |
| Add private note              | Open ticket → Note (Internal) → Update         |
| Send note as email            | Open ticket → Note (Public) → Update           |
| Change status                 | Open ticket → State dropdown → Update          |
| Set priority                  | Open ticket → Priority field → Update          |
| Search for a ticket           | Top search bar → Enter ticket # or keywords    |
| Filter by status              | Overview → Select filter (New, In-progress...) |
| View on mobile                | Open URL in phone browser, same login           |

---

### 8. FAQ

**Q: I accidentally claimed a ticket that should go to someone else.**
A: Contact your Super Admin to reassign the ticket.

**Q: A ticket was resolved but the end user replied again.**
A: The ticket will automatically reopen with status "Reopened."

**Q: I need to pass a ticket to a colleague.**
A: Contact your Super Admin — only admins can reassign tickets.

**Q: How do I know if a ticket is escalated?**
A: Escalated tickets show a red warning indicator in the ticket view.

**Q: Can the end user see my internal notes?**
A: No. Internal notes are only visible to consultants. Only "Public" notes or email replies are sent to the end user.

---

## Part C: End User Guide (Email-Based)

---

### How to Raise a Support Ticket

1. **Compose an email** to: **Helpdesk@aurogroup.com**
2. Add others in **TO** or **CC** if relevant
3. Write a **clear subject line** describing your issue
4. Describe the issue in detail in the **email body**
5. **Attach** screenshots or files if needed
6. **Send** the email

### What Happens Next

1. You'll receive an **auto-acknowledgment email** within minutes
2. The acknowledgment includes your **Ticket Number** (e.g., T00001-26)
3. A consultant will review and respond to your ticket

### Continuing the Conversation

- **Reply to the acknowledgment email** to add information
- **Do NOT remove** the ticket number from the subject line
- All replies are automatically tracked under the same ticket

### Important Tips

| ✅ Do                                 | ❌ Don't                                    |
|--------------------------------------|---------------------------------------------|
| Use a descriptive subject line       | Remove the ticket number from the subject   |
| Reply to the existing email thread   | Start a new email for the same issue        |
| Attach relevant screenshots          | Include passwords or sensitive data in email |

---

*End of Operations & User Documentation*
