# ─────────────────────────────────────────────────────────────
# Bi-Monthly ITSM Analytics Report Generator
# Cloud Function (Gen2) — Python 3.12
#
# Triggered by Cloud Scheduler on 1st and 15th of each month
# Fetches analytics from Zammad API, generates PDF + Excel,
# and emails the report via Microsoft 365 SMTP.
# ─────────────────────────────────────────────────────────────

import os
import json
import smtplib
from email.mime.multipart import MIMEMultipart
from email.mime.application import MIMEApplication
from email.mime.text import MIMEText
from datetime import datetime, timedelta
from io import BytesIO
from collections import defaultdict

import requests
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from weasyprint import HTML
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
from google.cloud import secretmanager

# ── Configuration ────────────────────────────────────────────

ZAMMAD_URL = os.environ.get("ZAMMAD_URL", "https://helpdesk.aurogroup.com")
SMTP_HOST = "smtp.office365.com"
SMTP_PORT = 587
SENDER = "Helpdesk@aurogroup.com"
SENDER_NAME = "Auro Group IT Helpdesk"


# ── Secret Manager ───────────────────────────────────────────

def get_secret(secret_id: str) -> str:
    """Retrieve secret from GCP Secret Manager."""
    client = secretmanager.SecretManagerServiceClient()
    project_id = os.environ.get("GCP_PROJECT", "aurogroup-itsm")
    name = f"projects/{project_id}/secrets/{secret_id}/versions/latest"
    response = client.access_secret_version(request={"name": name})
    return response.payload.data.decode("UTF-8")


# ── Zammad API ───────────────────────────────────────────────

def fetch_analytics(api_token: str, start_date: str, end_date: str) -> dict:
    """Fetch ticket analytics from Zammad REST API."""
    headers = {"Authorization": f"Token token={api_token}"}

    # Fetch all tickets in the date range
    all_tickets = []
    page = 1
    per_page = 200

    while True:
        url = (
            f"{ZAMMAD_URL}/api/v1/tickets/search?"
            f"query=created_at:[{start_date} TO {end_date}]"
            f"&limit={per_page}&page={page}"
        )
        response = requests.get(url, headers=headers, timeout=30)
        response.raise_for_status()
        tickets = response.json()

        if not tickets:
            break

        all_tickets.extend(tickets)
        if len(tickets) < per_page:
            break
        page += 1

    # Fetch all currently open tickets (backlog)
    backlog_url = (
        f"{ZAMMAD_URL}/api/v1/tickets/search?"
        f"query=state.name:(new OR open OR \"pending reminder\")"
        f"&limit=2000"
    )
    backlog_resp = requests.get(backlog_url, headers=headers, timeout=30)
    backlog_tickets = backlog_resp.json() if backlog_resp.ok else []

    # Fetch groups for name mapping
    groups_resp = requests.get(f"{ZAMMAD_URL}/api/v1/groups", headers=headers, timeout=15)
    groups_map = {}
    if groups_resp.ok:
        for g in groups_resp.json():
            groups_map[g["id"]] = g["name"]

    # Fetch users for consultant mapping
    users_resp = requests.get(f"{ZAMMAD_URL}/api/v1/users?limit=500", headers=headers, timeout=15)
    users_map = {}
    if users_resp.ok:
        for u in users_resp.json():
            users_map[u["id"]] = f"{u.get('firstname', '')} {u.get('lastname', '')}".strip()

    # ── Compute KPIs ─────────────────────────────────────────
    analytics = {
        "period_start": start_date,
        "period_end": end_date,
        "total_created": len(all_tickets),
        "total_closed": 0,
        "total_reopened": 0,
        "open_backlog": len(backlog_tickets),
        "avg_first_response_hours": 0,
        "avg_resolution_hours": 0,
        "sla_compliance_pct": 0,
        "escalated_count": 0,
        "by_status": defaultdict(int),
        "by_group": defaultdict(int),
        "by_priority": defaultdict(int),
        "by_consultant": defaultdict(lambda: {"assigned": 0, "resolved": 0}),
        "by_day": defaultdict(lambda: {"created": 0, "closed": 0}),
    }

    first_response_times = []
    resolution_times = []
    sla_met = 0
    sla_total = 0

    for ticket in all_tickets:
        state = ticket.get("state", {}).get("name", ticket.get("state_id", "unknown"))
        if isinstance(state, int):
            state = str(state)

        # Status counts
        analytics["by_status"][state] += 1

        if state in ("closed", "completed"):
            analytics["total_closed"] += 1
        if state == "reopened":
            analytics["total_reopened"] += 1

        # Group counts
        group_id = ticket.get("group_id")
        group_name = groups_map.get(group_id, f"Group {group_id}")
        analytics["by_group"][group_name] += 1

        # Priority counts
        priority = ticket.get("priority", {}).get("name", ticket.get("priority_id", "Unknown"))
        if isinstance(priority, int):
            priority = str(priority)
        analytics["by_priority"][priority] += 1

        # Consultant workload
        owner_id = ticket.get("owner_id")
        if owner_id and owner_id != 1:
            consultant_name = users_map.get(owner_id, f"User {owner_id}")
            analytics["by_consultant"][consultant_name]["assigned"] += 1
            if state in ("closed", "completed"):
                analytics["by_consultant"][consultant_name]["resolved"] += 1

        # Daily breakdown
        created_at = ticket.get("created_at", "")
        if created_at:
            day = created_at[:10]
            analytics["by_day"][day]["created"] += 1
            if state in ("closed", "completed"):
                analytics["by_day"][day]["closed"] += 1

        # First response time
        first_response = ticket.get("first_response_at")
        if first_response and created_at:
            try:
                created_dt = datetime.fromisoformat(created_at.replace("Z", "+00:00"))
                response_dt = datetime.fromisoformat(first_response.replace("Z", "+00:00"))
                fr_hours = (response_dt - created_dt).total_seconds() / 3600
                first_response_times.append(fr_hours)

                sla_total += 1
                if fr_hours <= 24:
                    sla_met += 1
            except (ValueError, TypeError):
                pass

        # Resolution time
        close_at = ticket.get("close_at")
        if close_at and created_at:
            try:
                created_dt = datetime.fromisoformat(created_at.replace("Z", "+00:00"))
                close_dt = datetime.fromisoformat(close_at.replace("Z", "+00:00"))
                res_hours = (close_dt - created_dt).total_seconds() / 3600
                resolution_times.append(res_hours)
            except (ValueError, TypeError):
                pass

        # Escalation count
        if ticket.get("escalation_at"):
            analytics["escalated_count"] += 1

    # Averages
    if first_response_times:
        analytics["avg_first_response_hours"] = sum(first_response_times) / len(first_response_times)
    if resolution_times:
        analytics["avg_resolution_hours"] = sum(resolution_times) / len(resolution_times)
    if sla_total > 0:
        analytics["sla_compliance_pct"] = (sla_met / sla_total) * 100

    # Convert defaultdicts to regular dicts for JSON serialization
    analytics["by_status"] = dict(analytics["by_status"])
    analytics["by_group"] = dict(analytics["by_group"])
    analytics["by_priority"] = dict(analytics["by_priority"])
    analytics["by_consultant"] = dict(analytics["by_consultant"])
    analytics["by_day"] = dict(analytics["by_day"])

    return analytics


# ── Chart Generation ─────────────────────────────────────────

def generate_charts(analytics: dict) -> dict:
    """Generate chart images as bytes for embedding in PDF."""
    charts = {}
    plt.style.use("seaborn-v0_8-whitegrid")

    # ── Status Distribution (Donut Chart) ────────────────────
    if analytics["by_status"]:
        fig, ax = plt.subplots(figsize=(6, 4))
        statuses = list(analytics["by_status"].keys())
        counts = list(analytics["by_status"].values())
        colors = ["#4285F4", "#34A853", "#FBBC05", "#EA4335", "#9C27B0", "#FF9800"]
        wedges, texts, autotexts = ax.pie(
            counts, labels=statuses, autopct='%1.0f%%',
            colors=colors[:len(statuses)], startangle=90, pctdistance=0.85
        )
        centre_circle = plt.Circle((0, 0), 0.55, fc='white')
        ax.add_artist(centre_circle)
        ax.set_title("Tickets by Status", fontweight="bold", pad=20)
        buf = BytesIO()
        fig.savefig(buf, format="png", dpi=150, bbox_inches="tight")
        charts["status_chart"] = buf.getvalue()
        plt.close(fig)

    # ── Priority Distribution (Bar Chart) ────────────────────
    if analytics["by_priority"]:
        fig, ax = plt.subplots(figsize=(6, 4))
        priorities = list(analytics["by_priority"].keys())
        counts = list(analytics["by_priority"].values())
        priority_colors = {"Critical": "#EA4335", "High": "#FF9800", "Medium": "#FBBC05", "Low": "#34A853"}
        bar_colors = [priority_colors.get(p, "#4285F4") for p in priorities]
        ax.barh(priorities, counts, color=bar_colors)
        ax.set_xlabel("Ticket Count")
        ax.set_title("Tickets by Priority", fontweight="bold")
        buf = BytesIO()
        fig.savefig(buf, format="png", dpi=150, bbox_inches="tight")
        charts["priority_chart"] = buf.getvalue()
        plt.close(fig)

    # ── Trend Over Time (Line Chart) ─────────────────────────
    if analytics["by_day"]:
        fig, ax = plt.subplots(figsize=(8, 4))
        days = sorted(analytics["by_day"].keys())
        created = [analytics["by_day"][d]["created"] for d in days]
        closed = [analytics["by_day"][d]["closed"] for d in days]
        ax.plot(days, created, marker="o", label="Created", color="#4285F4", linewidth=2)
        ax.plot(days, closed, marker="s", label="Closed", color="#34A853", linewidth=2)
        ax.set_xlabel("Date")
        ax.set_ylabel("Tickets")
        ax.set_title("Daily Ticket Trend", fontweight="bold")
        ax.legend()
        plt.xticks(rotation=45, ha="right")
        buf = BytesIO()
        fig.savefig(buf, format="png", dpi=150, bbox_inches="tight")
        charts["trend_chart"] = buf.getvalue()
        plt.close(fig)

    # ── Consultant Workload (Horizontal Bar) ─────────────────
    if analytics["by_consultant"]:
        fig, ax = plt.subplots(figsize=(8, 5))
        consultants = list(analytics["by_consultant"].keys())
        assigned = [analytics["by_consultant"][c]["assigned"] for c in consultants]
        resolved = [analytics["by_consultant"][c]["resolved"] for c in consultants]
        y_pos = range(len(consultants))

        ax.barh(y_pos, assigned, height=0.4, label="Assigned", color="#4285F4", align="center")
        ax.barh([y + 0.4 for y in y_pos], resolved, height=0.4, label="Resolved", color="#34A853", align="center")
        ax.set_yticks([y + 0.2 for y in y_pos])
        ax.set_yticklabels(consultants)
        ax.set_xlabel("Ticket Count")
        ax.set_title("Consultant Workload", fontweight="bold")
        ax.legend()
        buf = BytesIO()
        fig.savefig(buf, format="png", dpi=150, bbox_inches="tight")
        charts["workload_chart"] = buf.getvalue()
        plt.close(fig)

    return charts


# ── PDF Report ───────────────────────────────────────────────

def generate_pdf(analytics: dict) -> bytes:
    """Generate a PDF report with charts and tables."""
    import base64

    charts = generate_charts(analytics)

    # Convert chart bytes to base64 for embedding in HTML
    chart_imgs = {}
    for name, data in charts.items():
        chart_imgs[name] = base64.b64encode(data).decode("utf-8")

    # Build group table rows
    group_rows = ""
    for group, count in sorted(analytics["by_group"].items(), key=lambda x: -x[1]):
        group_rows += f"<tr><td>{group}</td><td>{count}</td></tr>"

    # Build consultant table rows
    consultant_rows = ""
    for name, data in sorted(analytics["by_consultant"].items(), key=lambda x: -x[1]["assigned"]):
        consultant_rows += f"<tr><td>{name}</td><td>{data['assigned']}</td><td>{data['resolved']}</td></tr>"

    html_content = f"""
    <html>
    <head><style>
        @page {{ margin: 30px; }}
        body {{ font-family: Arial, Helvetica, sans-serif; margin: 0; padding: 20px; color: #333; }}
        h1 {{ color: #1a73e8; font-size: 24px; border-bottom: 3px solid #1a73e8; padding-bottom: 10px; }}
        h2 {{ color: #1a73e8; font-size: 18px; margin-top: 30px; }}
        .period {{ color: #666; font-size: 14px; margin-bottom: 20px; }}
        table {{ border-collapse: collapse; width: 100%; margin: 15px 0; font-size: 13px; }}
        th, td {{ border: 1px solid #ddd; padding: 8px 12px; text-align: left; }}
        th {{ background-color: #1a73e8; color: white; font-weight: bold; }}
        tr:nth-child(even) {{ background-color: #f8f9fa; }}
        .kpi-grid {{ display: flex; flex-wrap: wrap; gap: 12px; margin: 20px 0; }}
        .kpi-card {{ background: linear-gradient(135deg, #f8f9fa 0%, #e8eaed 100%);
                     border-radius: 10px; padding: 18px; text-align: center;
                     flex: 1; min-width: 140px; border: 1px solid #dadce0; }}
        .kpi-value {{ font-size: 32px; font-weight: bold; color: #1a73e8; }}
        .kpi-label {{ font-size: 11px; color: #5f6368; margin-top: 4px; text-transform: uppercase;
                      letter-spacing: 0.5px; }}
        .chart-container {{ margin: 20px 0; text-align: center; }}
        .chart-container img {{ max-width: 100%; height: auto; }}
        .footer {{ margin-top: 40px; text-align: center; color: #999; font-size: 11px;
                   border-top: 1px solid #eee; padding-top: 10px; }}
    </style></head>
    <body>
        <h1>Auro Group ITSM — Bi-Monthly Analytics Report</h1>
        <p class="period">Period: {analytics['period_start']} to {analytics['period_end']}</p>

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
                <div class="kpi-value">{analytics['total_reopened']}</div>
                <div class="kpi-label">Reopened</div>
            </div>
            <div class="kpi-card">
                <div class="kpi-value">{analytics['open_backlog']}</div>
                <div class="kpi-label">Open Backlog</div>
            </div>
            <div class="kpi-card">
                <div class="kpi-value">{analytics['avg_first_response_hours']:.1f}h</div>
                <div class="kpi-label">Avg First Response</div>
            </div>
            <div class="kpi-card">
                <div class="kpi-value">{analytics['avg_resolution_hours']:.1f}h</div>
                <div class="kpi-label">Avg Resolution</div>
            </div>
            <div class="kpi-card">
                <div class="kpi-value">{analytics['sla_compliance_pct']:.0f}%</div>
                <div class="kpi-label">SLA Compliance</div>
            </div>
            <div class="kpi-card">
                <div class="kpi-value">{analytics['escalated_count']}</div>
                <div class="kpi-label">Escalated</div>
            </div>
        </div>

        {"<h2>Tickets by Status</h2><div class='chart-container'><img src='data:image/png;base64," + chart_imgs.get("status_chart", "") + "'/></div>" if "status_chart" in chart_imgs else ""}

        {"<h2>Tickets by Priority</h2><div class='chart-container'><img src='data:image/png;base64," + chart_imgs.get("priority_chart", "") + "'/></div>" if "priority_chart" in chart_imgs else ""}

        {"<h2>Daily Trend</h2><div class='chart-container'><img src='data:image/png;base64," + chart_imgs.get("trend_chart", "") + "'/></div>" if "trend_chart" in chart_imgs else ""}

        <h2>Tickets by Group</h2>
        <table>
            <tr><th>Group</th><th>Count</th></tr>
            {group_rows}
        </table>

        {"<h2>Consultant Workload</h2><div class='chart-container'><img src='data:image/png;base64," + chart_imgs.get("workload_chart", "") + "'/></div>" if "workload_chart" in chart_imgs else ""}

        <table>
            <tr><th>Consultant</th><th>Assigned</th><th>Resolved</th></tr>
            {consultant_rows}
        </table>

        <div class="footer">
            Generated automatically by Auro Group ITSM on {datetime.now().strftime('%d %b %Y at %H:%M IST')}
        </div>
    </body>
    </html>
    """

    pdf_bytes = HTML(string=html_content).write_pdf()
    return pdf_bytes


# ── Excel Report ─────────────────────────────────────────────

def generate_excel(analytics: dict) -> bytes:
    """Generate Excel workbook with analytics data."""
    wb = Workbook()

    header_font = Font(bold=True, color="FFFFFF", size=11)
    header_fill = PatternFill(start_color="1A73E8", end_color="1A73E8", fill_type="solid")
    header_align = Alignment(horizontal="center")
    thin_border = Border(
        left=Side(style='thin'), right=Side(style='thin'),
        top=Side(style='thin'), bottom=Side(style='thin')
    )

    def style_header(ws, row=1):
        for cell in ws[row]:
            cell.font = header_font
            cell.fill = header_fill
            cell.alignment = header_align
            cell.border = thin_border

    # ── Summary Sheet ────────────────────────────────────────
    ws = wb.active
    ws.title = "Summary"
    ws.column_dimensions["A"].width = 30
    ws.column_dimensions["B"].width = 25
    ws.append(["Metric", "Value"])
    style_header(ws)
    ws.append(["Report Period", f"{analytics['period_start']} to {analytics['period_end']}"])
    ws.append(["Total Tickets Created", analytics["total_created"]])
    ws.append(["Total Tickets Closed", analytics["total_closed"]])
    ws.append(["Total Tickets Reopened", analytics["total_reopened"]])
    ws.append(["Open Backlog", analytics["open_backlog"]])
    ws.append(["Avg First Response (hrs)", round(analytics["avg_first_response_hours"], 1)])
    ws.append(["Avg Resolution Time (hrs)", round(analytics["avg_resolution_hours"], 1)])
    ws.append(["SLA Compliance %", round(analytics["sla_compliance_pct"], 1)])
    ws.append(["Escalated Tickets", analytics["escalated_count"]])

    # ── By Status Sheet ──────────────────────────────────────
    ws2 = wb.create_sheet("By Status")
    ws2.column_dimensions["A"].width = 25
    ws2.column_dimensions["B"].width = 15
    ws2.append(["Status", "Count"])
    style_header(ws2)
    for status, count in analytics["by_status"].items():
        ws2.append([status, count])

    # ── By Group Sheet ───────────────────────────────────────
    ws3 = wb.create_sheet("By Group")
    ws3.column_dimensions["A"].width = 30
    ws3.column_dimensions["B"].width = 15
    ws3.append(["Group", "Count"])
    style_header(ws3)
    for group, count in sorted(analytics["by_group"].items(), key=lambda x: -x[1]):
        ws3.append([group, count])

    # ── By Priority Sheet ────────────────────────────────────
    ws4 = wb.create_sheet("By Priority")
    ws4.column_dimensions["A"].width = 20
    ws4.column_dimensions["B"].width = 15
    ws4.append(["Priority", "Count"])
    style_header(ws4)
    for priority, count in analytics["by_priority"].items():
        ws4.append([priority, count])

    # ── By Consultant Sheet ──────────────────────────────────
    ws5 = wb.create_sheet("By Consultant")
    ws5.column_dimensions["A"].width = 25
    ws5.column_dimensions["B"].width = 15
    ws5.column_dimensions["C"].width = 15
    ws5.append(["Consultant", "Assigned", "Resolved"])
    style_header(ws5)
    for name, data in sorted(analytics["by_consultant"].items(), key=lambda x: -x[1]["assigned"]):
        ws5.append([name, data["assigned"], data["resolved"]])

    # ── Daily Trend Sheet ────────────────────────────────────
    ws6 = wb.create_sheet("Daily Trend")
    ws6.column_dimensions["A"].width = 15
    ws6.column_dimensions["B"].width = 15
    ws6.column_dimensions["C"].width = 15
    ws6.append(["Date", "Created", "Closed"])
    style_header(ws6)
    for day in sorted(analytics["by_day"].keys()):
        ws6.append([day, analytics["by_day"][day]["created"], analytics["by_day"][day]["closed"]])

    buffer = BytesIO()
    wb.save(buffer)
    return buffer.getvalue()


# ── Email Sender ─────────────────────────────────────────────

def send_email(recipient: str, subject: str, body_text: str,
               pdf_bytes: bytes, excel_bytes: bytes, period_label: str):
    """Send email with PDF and Excel attachments via M365 SMTP."""
    smtp_user = SENDER
    smtp_pass = get_secret("smtp-app-password")

    msg = MIMEMultipart()
    msg["From"] = f"{SENDER_NAME} <{SENDER}>"
    msg["To"] = recipient
    msg["Subject"] = subject

    msg.attach(MIMEText(body_text, "plain"))

    # Attach PDF
    pdf_att = MIMEApplication(pdf_bytes, _subtype="pdf")
    pdf_att.add_header(
        "Content-Disposition", "attachment",
        filename=f"ITSM_Report_{period_label}.pdf"
    )
    msg.attach(pdf_att)

    # Attach Excel
    xlsx_att = MIMEApplication(
        excel_bytes,
        _subtype="vnd.openxmlformats-officedocument.spreadsheetml.sheet"
    )
    xlsx_att.add_header(
        "Content-Disposition", "attachment",
        filename=f"ITSM_Report_{period_label}.xlsx"
    )
    msg.attach(xlsx_att)

    with smtplib.SMTP(SMTP_HOST, SMTP_PORT) as server:
        server.starttls()
        server.login(smtp_user, smtp_pass)
        server.send_message(msg)


# ── Cloud Function Entry Point ───────────────────────────────

def generate_report(request):
    """Cloud Function entry point — triggered by Cloud Scheduler."""
    request_json = request.get_json(silent=True) or {}
    recipient = request_json.get("recipient", "vamsiganesh.k@aurogroup.com")

    # Determine report period
    today = datetime.now()
    if today.day <= 15:
        # Report covers 16th of previous month to end of previous month
        end_date = (today.replace(day=1) - timedelta(days=1))
        start_date = end_date.replace(day=16)
    else:
        # Report covers 1st to 15th of current month
        start_date = today.replace(day=1)
        end_date = today.replace(day=15)

    period_label = f"{start_date.strftime('%Y%m%d')}_to_{end_date.strftime('%Y%m%d')}"

    print(f"Generating report for period: {start_date.date()} to {end_date.date()}")

    # Fetch data
    api_token = get_secret("zammad-api-token")
    analytics = fetch_analytics(
        api_token,
        start_date.strftime("%Y-%m-%d"),
        end_date.strftime("%Y-%m-%d")
    )

    print(f"Analytics: {analytics['total_created']} created, "
          f"{analytics['total_closed']} closed, "
          f"{analytics['escalated_count']} escalated")

    # Generate reports
    pdf_bytes = generate_pdf(analytics)
    excel_bytes = generate_excel(analytics)

    # Email subject
    subject = (
        f"Auro Group ITSM — Bi-Monthly Analytics Report "
        f"({start_date.strftime('%d %b')} – {end_date.strftime('%d %b %Y')})"
    )

    # Email body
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

    # Send email
    send_email(recipient, subject, body, pdf_bytes, excel_bytes, period_label)

    print(f"Report sent successfully to {recipient}")
    return json.dumps({"status": "success", "period": period_label}), 200
