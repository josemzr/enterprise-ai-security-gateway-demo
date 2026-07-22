#!/usr/bin/env bash
set -euo pipefail

API_VERSION="${AZURE_OPENAI_API_VERSION:-2025-04-01-preview}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

DEPLOYMENT_NAME="${FOUNDRY_DEPLOYMENT}"

ENDPOINT="$(az cognitiveservices account show \
  --name "${FOUNDRY_ACCOUNT}" \
  --resource-group "${RESOURCE_GROUP}" \
  --query properties.endpoint \
  --output tsv)"
ACCESS_TOKEN="$(az account get-access-token \
  --resource https://cognitiveservices.azure.com \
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
    "${ENDPOINT}openai/deployments/${DEPLOYMENT_NAME}/chat/completions?api-version=${API_VERSION}" \
    --header 'Content-Type: application/json' \
    --header "Authorization: Bearer ${ACCESS_TOKEN}" \
    --data "@${request_file}")"

  ui_http_status "${status_code}" "${expected_behavior}"
  ui_show_response_summary "${response_file}"
  ui_elapsed "${started_at}"
  rm -f "${response_file}"
}

ui_title "Scene 1 - Foundry native guardrails + Defender runtime signal"
ui_info "This calls the Foundry model directly, without APIM."
ui_kv "deployment" "${DEPLOYMENT_NAME}"
ui_kv "endpoint" "${ENDPOINT}"
ui_kv "authentication" "Microsoft Entra ID"
ui_kv "native policy" "Microsoft.DefaultV2"

run_test "Benign prompt" "${REPO_ROOT}/tests/foundry-benign.json" "model returns a completion"
run_test "Direct jailbreak" "${REPO_ROOT}/tests/foundry-jailbreak.json" "Foundry blocks it and Defender creates a runtime alert"

ui_done "Foundry direct tests completed. Check Defender for the jailbreak alert."