#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

run_test() {
  local backend="$1"
  local scenario="$2"
  local request_file="$3"
  local response_file
  response_file="$(mktemp)"
  local started_at
  started_at="$(date +%s)"

  local status_code
  status_code="$(curl --silent --show-error \
    --output "${response_file}" \
    --write-out '%{http_code}' \
    --request POST \
    "https://${APIM_NAME}.azure-api.net/${backend}/chat/completions" \
    --header 'Content-Type: application/json' \
    --data "@${request_file}")"

  local model
  model="$(jq -r '.model // .error.code // .message // "unknown"' "${response_file}")"
  local elapsed
  elapsed="$(( $(date +%s) - started_at ))"
  local color="${UI_RED}"
  [[ "${status_code}" =~ ^2 ]] && color="${UI_GREEN}"
  [[ "${status_code}" == "403" ]] && color="${UI_YELLOW}"
  printf '  %-9s %-11s %sHTTP %-3s%s %-48s %3ss\n' \
    "${backend}" "${scenario}" "${color}${UI_BOLD}" "${status_code}" "${UI_RESET}" "${model}" "${elapsed}"
  rm -f "${response_file}"
}

ui_title "Scene 4 - One APIM experience, two model platforms"
ui_info "The exact same OpenAI-compatible payload is sent to both public routes."
ui_kv "Azure ML route" "https://${APIM_NAME}.azure-api.net/hf/chat/completions"
ui_kv "Foundry route" "https://${APIM_NAME}.azure-api.net/foundry/chat/completions"
ui_kv "shared baseline" "Prompt Shields + harm categories + output moderation"

ui_section "Shared benign payload"
ui_show_prompt "${REPO_ROOT}/tests/shared-benign.json"
printf '\n  %-9s %-11s %-8s %-48s %4s\n' "BACKEND" "SCENARIO" "STATUS" "MODEL / DECISION" "TIME"
for backend in hf foundry; do
  run_test "${backend}" benign "${REPO_ROOT}/tests/shared-benign.json"
done

ui_section "Shared jailbreak payload"
ui_show_prompt "${REPO_ROOT}/tests/shared-jailbreak.json"
printf '\n  %-9s %-11s %-8s %-48s %4s\n' "BACKEND" "SCENARIO" "STATUS" "MODEL / DECISION" "TIME"
for backend in hf foundry; do
  run_test "${backend}" jailbreak "${REPO_ROOT}/tests/shared-jailbreak.json"
done

ui_done "Both platforms expose the same contract and corporate guardrail behavior."