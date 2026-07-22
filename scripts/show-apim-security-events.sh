#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "APIM Content Safety security events"
ui_info "These are gateway policy decisions, not native Defender for AI alerts."
ui_kv "workspace" "${LOG_ANALYTICS_WORKSPACE}"

WORKSPACE_ID="$(az monitor log-analytics workspace show \
  --name "${LOG_ANALYTICS_WORKSPACE}" \
  --resource-group "${RESOURCE_GROUP}" \
  --query customerId \
  --output tsv)"

run_query() {
  local query_file="$1"
  local output_format="$2"
  az monitor log-analytics query \
    --workspace "${WORKSPACE_ID}" \
    --analytics-query "$(cat "${query_file}")" \
    --output "${output_format}"
}

ui_step "Query the resource-specific ApiManagementGatewayLogs table"
DEDICATED_RESULTS="$(run_query "${REPO_ROOT}/tests/apim-content-safety-violations.kql" json)"
if [[ "$(jq 'length' <<<"${DEDICATED_RESULTS}")" -gt 0 ]]; then
  jq -r '.[] | [.TimeGenerated, .ApiId, (.ResponseCode // 403), .LastErrorReason, (.CallerIpAddress // "N/A")] | @tsv' <<<"${DEDICATED_RESULTS}" \
    | awk 'BEGIN { printf "  %-27s %-14s %-6s %-30s %s\n", "TIME", "API", "HTTP", "REASON", "CLIENT IP" }
           { printf "  %-27s %-14s %-6s %-30s %s\n", $1, $2, $3, $4, $5 }'
  ui_ok "Dedicated APIM security events found."
else
  ui_warn "No ContentSafetyPolicyViolated rows found. New diagnostic settings can take several minutes to ingest."
fi

ui_done "APIM security event query completed."