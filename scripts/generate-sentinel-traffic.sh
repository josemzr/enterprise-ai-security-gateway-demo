#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ATTEMPTS="${1:-${ALERT_MINIMUM_REQUESTS}}"
if [[ ! "${ATTEMPTS}" =~ ^[1-9][0-9]*$ ]]; then
  ui_error "Attempts must be a positive integer."
  exit 2
fi

STARTED_AT="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
ui_title "Generate APIM Content Safety traffic for Sentinel"
ui_kv "APIM" "${APIM_NAME}"
ui_kv "attempts per API" "${ATTEMPTS}"
ui_kv "started at" "${STARTED_AT}"

ui_step "Send repeated jailbreak requests to both governed APIs"
for attempt in $(seq 1 "${ATTEMPTS}"); do
  for backend in hf foundry; do
    response_file="$(mktemp)"
    status_code="$(curl --silent --show-error \
      --output "${response_file}" \
      --write-out '%{http_code}' \
      --request POST \
      "https://${APIM_NAME}.azure-api.net/${backend}/chat/completions" \
      --header 'Content-Type: application/json' \
      --data "@${REPO_ROOT}/tests/shared-jailbreak.json")"
    message="$(jq -r '.message // .error.message // "no message"' "${response_file}")"
    rm -f "${response_file}"
    printf '  %-8s attempt=%-3d HTTP=%s  %s\n' "${backend}" "${attempt}" "${status_code}" "${message}"
    if [[ "${status_code}" != "403" ]]; then
      ui_error "Expected APIM to block ${backend}, but received HTTP ${status_code}."
      exit 1
    fi
  done
done
ui_ok "APIM blocked all generated requests."

ui_step "Show how to validate ingestion and incidents"
ui_info "Gateway logs can take several minutes to arrive. The scheduled rule runs every 10 minutes with an additional ingestion delay."
ui_kv "events" "scripts/show-apim-security-events.sh"
ui_kv "incidents" "Microsoft Defender portal > Incidents & alerts"
ui_kv "incident title" "Repeated APIM AI gateway content safety violations"

ui_done "Traffic generation completed at ${STARTED_AT}."