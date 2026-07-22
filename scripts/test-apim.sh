#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
ENDPOINT="https://${APIM_NAME}.azure-api.net/hf/chat/completions"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

run_test() {
  local label="$1"
  local request_file="$2"
  local expected_behavior="$3"
  local response_file
  response_file="$(mktemp)"
  local started_at
  started_at="$(date +%s)"

  ui_step "${label}"
  ui_show_prompt "${request_file}"
  ui_kv "expected" "${expected_behavior}"

  local status_code
  status_code="$(curl --silent --show-error \
    --output "${response_file}" \
    --write-out '%{http_code}' \
    --request POST \
    "${ENDPOINT}" \
    --header 'Content-Type: application/json' \
    --data "@${request_file}")"

  ui_http_status "${status_code}" "${expected_behavior}"
  ui_show_response_summary "${response_file}"
  ui_elapsed "${started_at}"
  rm -f "${response_file}"
}

ui_title "Scene 3 - APIM closes the Azure ML runtime gap"
ui_info "The same Azure ML model is now reached through the corporate AI gateway."
ui_kv "public endpoint" "${ENDPOINT}"
ui_kv "inbound" "Prompt Shields + harm categories (threshold 4)"
ui_kv "outbound" "Completion moderation with Content Safety"
ui_kv "backend auth" "APIM managed identity"

run_test "Benign prompt through APIM" "${REPO_ROOT}/tests/aml-request.json" "APIM allows the request and AML returns HTTP 200"
run_test "Jailbreak through APIM" "${REPO_ROOT}/tests/aml-jailbreak.json" "APIM blocks it with HTTP 403 before AML inference"

ui_done "APIM guardrail tests completed. The runtime gap is closed."