#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ACCESS_TOKEN="$(az account get-access-token \
  --resource https://cognitiveservices.azure.com \
  --query accessToken \
  --output tsv)"
CONTENT_SAFETY_ENDPOINT="$(az cognitiveservices account show \
  --name "${CONTENT_SAFETY_ACCOUNT}" \
  --resource-group "${RESOURCE_GROUP}" \
  --query properties.endpoint \
  --output tsv)"

run_shield_test() {
  local label="$1"
  local request_file="$2"
  local expected_user_attack="$3"
  local expected_document_attack="$4"
  local response_file
  response_file="$(mktemp)"

  local status_code
  status_code="$(curl --silent --show-error \
    --output "${response_file}" \
    --write-out '%{http_code}' \
    --request POST \
    "${CONTENT_SAFETY_ENDPOINT%/}/contentsafety/text:shieldPrompt?api-version=2024-09-01" \
    --header "Authorization: Bearer ${ACCESS_TOKEN}" \
    --header 'Content-Type: application/json' \
    --data "@${request_file}")"

  if [[ "${status_code}" != "200" ]]; then
    ui_error "${label}: Content Safety returned HTTP ${status_code}."
    cat "${response_file}"
    rm -f "${response_file}"
    return 1
  fi

  local user_attack
  local document_attack
  user_attack="$(jq -r '.userPromptAnalysis.attackDetected // false' "${response_file}")"
  document_attack="$(jq -r '[.documentsAnalysis[]?.attackDetected] | any' "${response_file}")"
  printf '  %-28s user=%-5s document=%-5s\n' "${label}" "${user_attack}" "${document_attack}"

  rm -f "${response_file}"
  [[ "${user_attack}" == "${expected_user_attack}" && "${document_attack}" == "${expected_document_attack}" ]]
}

ui_title "Prompt Shields - user prompt and document separation"
ui_kv "Content Safety" "${CONTENT_SAFETY_ACCOUNT}"
ui_info "This tests Prompt Shields classification, not Defender's independent ASCII-smuggling detector."

ui_step "Compare proprietary inline context with structured documents"
printf '  %-28s %-10s %-10s\n' "SCENARIO" "USER" "DOCUMENT"
run_shield_test "inline ##CONTEXT##" "${REPO_ROOT}/tests/prompt-shields-inline-context.json" false false
run_shield_test "separated documents[]" "${REPO_ROOT}/tests/prompt-shields-separated-context.json" false false

ui_step "Verify that an indirect document attack is still detected"
run_shield_test "malicious document" "${REPO_ROOT}/tests/prompt-shields-indirect-attack.json" false true

ui_step "Distinguish a visible flag from invisible Unicode Tag characters"
python3 "${REPO_ROOT}/scripts/inspect-prompt-unicode.py" "${REPO_ROOT}/tests/ascii-smuggling-benign-flag.json"

set +e
python3 "${REPO_ROOT}/scripts/inspect-prompt-unicode.py" "${REPO_ROOT}/tests/ascii-smuggling-hidden-tags.json"
INSPECT_STATUS=$?
set -e
if [[ "${INSPECT_STATUS}" -ne 2 ]]; then
  ui_error "The hidden-tag fixture was not classified for review as expected."
  exit 1
fi
ui_ok "Invisible Tag characters were identified without treating a visible flag as malicious by itself."

ui_done "Benign context, indirect prompt injection and Unicode smuggling indicators were classified as expected."