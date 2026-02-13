#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
# setup_groups_users.sh — Create Groups & User Accounts
# Uses Zammad REST API to configure groups and consultants
#
# Prerequisites:
#   - Zammad is running and accessible
#   - API token is set (Super Admin → Profile → Token Access)
#
# Usage:
#   export ZAMMAD_URL="https://helpdesk.aurogroup.com"
#   export ZAMMAD_TOKEN="your-api-token"
#   bash setup_groups_users.sh
# ─────────────────────────────────────────────────────────────
set -euo pipefail

: "${ZAMMAD_URL:?Set ZAMMAD_URL environment variable}"
: "${ZAMMAD_TOKEN:?Set ZAMMAD_TOKEN environment variable}"

API="${ZAMMAD_URL}/api/v1"
AUTH="Authorization: Token token=${ZAMMAD_TOKEN}"
CT="Content-Type: application/json"

echo "═══════════════════════════════════════════════════════"
echo "  Auro Group ITSM — Group & User Setup"
echo "  Target: ${ZAMMAD_URL}"
echo "═══════════════════════════════════════════════════════"
echo ""

# ─────────────────────────────────────────────────────────────
# Helper function to create a group
# ─────────────────────────────────────────────────────────────
create_group() {
    local name="$1"
    local parent_id="${2:-}"

    local payload
    if [ -n "$parent_id" ]; then
        payload="{\"name\": \"${name}\", \"active\": true, \"parent_id\": ${parent_id}}"
    else
        payload="{\"name\": \"${name}\", \"active\": true}"
    fi

    local response
    response=$(curl -s -w "\n%{http_code}" -X POST "${API}/groups" \
        -H "$AUTH" -H "$CT" \
        -d "$payload")

    local http_code
    http_code=$(echo "$response" | tail -1)
    local body
    body=$(echo "$response" | sed '$d')

    if [[ "$http_code" =~ ^2 ]]; then
        local group_id
        group_id=$(echo "$body" | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])" 2>/dev/null || echo "?")
        echo "  ✅ Created group: ${name} (ID: ${group_id})"
        echo "$group_id"
    else
        echo "  ⚠️  Group '${name}' may already exist (HTTP ${http_code})"
        # Try to find existing group
        local existing_id
        existing_id=$(curl -s "${API}/groups" -H "$AUTH" | \
            python3 -c "import sys,json; groups=json.load(sys.stdin); print(next((g['id'] for g in groups if g['name']=='${name}'), '?'))" 2>/dev/null || echo "?")
        echo "$existing_id"
    fi
}

# ─────────────────────────────────────────────────────────────
# Helper function to create a user
# ─────────────────────────────────────────────────────────────
create_user() {
    local firstname="$1"
    local lastname="$2"
    local login="$3"
    local email="$4"
    local group_ids_json="$5"  # JSON array of group IDs

    local payload
    payload=$(cat <<EOF
{
    "firstname": "${firstname}",
    "lastname": "${lastname}",
    "login": "${login}",
    "email": "${email}",
    "password": "ChangeMe@2026!",
    "active": true,
    "roles": ["Agent"],
    "group_ids": ${group_ids_json}
}
EOF
)

    local response
    response=$(curl -s -w "\n%{http_code}" -X POST "${API}/users" \
        -H "$AUTH" -H "$CT" \
        -d "$payload")

    local http_code
    http_code=$(echo "$response" | tail -1)

    if [[ "$http_code" =~ ^2 ]]; then
        echo "  ✅ Created user: ${firstname} ${lastname} (${login})"
    else
        echo "  ⚠️  User '${login}' may already exist (HTTP ${http_code})"
    fi
}

# ─────────────────────────────────────────────────────────────
# STEP 1: Create Parent Groups
# ─────────────────────────────────────────────────────────────
echo "── Creating Parent Groups ──────────────────────────────"
FUNC_GROUP_ID=$(create_group "Functional Consultants")
TECH_GROUP_ID=$(create_group "Technical Consultants")
echo ""

# ─────────────────────────────────────────────────────────────
# STEP 2: Create Functional Subgroups
# ─────────────────────────────────────────────────────────────
echo "── Creating Functional Subgroups ───────────────────────"
FI_ID=$(create_group "FI" "$FUNC_GROUP_ID")
TRM_ID=$(create_group "TRM" "$FUNC_GROUP_ID")
MM_ID=$(create_group "MM" "$FUNC_GROUP_ID")
SD_ID=$(create_group "SD" "$FUNC_GROUP_ID")
PPQM_ID=$(create_group "PP-QM" "$FUNC_GROUP_ID")
REFX_ID=$(create_group "REFX" "$FUNC_GROUP_ID")
HCM_ID=$(create_group "HCM" "$FUNC_GROUP_ID")
SF_ID=$(create_group "SuccessFactors" "$FUNC_GROUP_ID")
echo ""

# ─────────────────────────────────────────────────────────────
# STEP 3: Create Technical Subgroups
# ─────────────────────────────────────────────────────────────
echo "── Creating Technical Subgroups ────────────────────────"
ABAP_ID=$(create_group "ABAP" "$TECH_GROUP_ID")
BASIS_ID=$(create_group "Basis" "$TECH_GROUP_ID")
SAC_ID=$(create_group "SAC" "$TECH_GROUP_ID")
CPI_ID=$(create_group "CPI" "$TECH_GROUP_ID")
echo ""

# ─────────────────────────────────────────────────────────────
# STEP 4: Create Consultant Accounts
# ─────────────────────────────────────────────────────────────
echo "── Creating Consultant Accounts ────────────────────────"
echo "  NOTE: Using placeholder emails — update with real emails"
echo ""

# Functional Consultants
create_user "Venkata" "SubbaRao"  "venkata.s"    "venkata.s@aurogroup.com"    "{\"${FI_ID}\": [\"full\"], \"${TRM_ID}\": [\"full\"]}"
create_user "Manoj"  ""          "manoj"         "manoj@aurogroup.com"         "{\"${FI_ID}\": [\"full\"], \"${TRM_ID}\": [\"full\"]}"
create_user "Arun"   ""          "arun"          "arun@aurogroup.com"          "{\"${MM_ID}\": [\"full\"], \"${SD_ID}\": [\"full\"]}"
create_user "Rohini" ""          "rohini"        "rohini@aurogroup.com"        "{\"${MM_ID}\": [\"full\"]}"
create_user "Hasith" ""          "hasith"        "hasith@aurogroup.com"        "{\"${MM_ID}\": [\"full\"]}"
create_user "Sunil"  ""          "sunil"         "sunil@aurogroup.com"         "{\"${SD_ID}\": [\"full\"]}"
create_user "Ibrahim" ""         "ibrahim"       "ibrahim@aurogroup.com"       "{\"${REFX_ID}\": [\"full\"]}"
create_user "Hackett" ""         "hackett"       "hackett@aurogroup.com"       "{\"${HCM_ID}\": [\"full\"], \"${SF_ID}\": [\"full\"]}"

# Technical Consultants
create_user "Pranathi" ""        "pranathi"      "pranathi@aurogroup.com"      "{\"${ABAP_ID}\": [\"full\"]}"
create_user "Phanish"  ""        "phanish"       "phanish@aurogroup.com"       "{\"${ABAP_ID}\": [\"full\"]}"
create_user "Sai"      "Krishna" "sai.krishna"   "sai.krishna@aurogroup.com"   "{\"${BASIS_ID}\": [\"full\"]}"
create_user "Jaya Vamsi" "Ganesh" "jaya.vamsi"   "jaya.vamsi@aurogroup.com"    "{\"${SAC_ID}\": [\"full\"]}"
create_user "RaghuBabu" ""       "raghu.babu"    "raghu.babu@aurogroup.com"    "{\"${CPI_ID}\": [\"full\"]}"

echo ""
echo "═══════════════════════════════════════════════════════"
echo "  Setup complete!"
echo ""
echo "  ⚠️  IMPORTANT:"
echo "  1. Update placeholder emails with real consultant"
echo "     email addresses before running this script."
echo "  2. Change default passwords after first login."
echo "  3. Verify group assignments in Zammad Admin UI."
echo "═══════════════════════════════════════════════════════"
