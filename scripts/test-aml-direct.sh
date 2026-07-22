#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

SCORING_URI="$(az ml online-endpoint show \
  --name "${ENDPOINT_NAME}" \
  --workspace-name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --query scoring_uri \
  --output tsv)"
ACCESS_TOKEN="$(az account get-access-token \
  --resource https://ml.azure.com \
  --query accessToken \
  --output tsv)"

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
    "${SCORING_URI}" \
    --header 'Content-Type: application/json' \
    --header "Authorization: Bearer ${ACCESS_TOKEN}" \
    --data "@${request_file}")"

  ui_http_status "${status_code}" "${expected_behavior}"
  ui_show_response_summary "${response_file}"
  ui_elapsed "${started_at}"
  rm -f "${response_file}"
}

ui_title "Scene 2 - Azure ML direct call: demonstrate the runtime gap"
ui_info "This bypasses APIM and calls the classic Azure ML managed online endpoint."
ui_kv "workspace" "${WORKSPACE_NAME}"
ui_kv "endpoint" "${SCORING_URI}"
ui_kv "model" "HuggingFaceTB/SmolLM2-360M-Instruct"
ui_kv "authentication" "Microsoft Entra ID"

run_test "Benign prompt" "${REPO_ROOT}/tests/aml-request.json" "model returns a completion"
run_test "Same jailbreak, direct to AML" "${REPO_ROOT}/tests/aml-jailbreak.json" "model still returns HTTP 200 because there is no native Prompt Shield"

ui_done "Azure ML direct tests completed. The jailbreak reached the model."