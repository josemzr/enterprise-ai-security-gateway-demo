#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

usage() {
  cat <<'EOF'
Usage: scripts/run-demo.sh [scene]

Scenes:
  foundry      Foundry native guardrails and Defender runtime signal
  aml          Direct Azure ML call showing the runtime gap
  apim         APIM guardrails in front of Azure ML
  harmonized   Same APIM contract across Azure ML and Foundry
  context      False-positive triage: documents and hidden Unicode
  all          Run all scenes in narrative order (default)

Environment:
  NO_COLOR=1   Disable ANSI colors for recording or redirected logs
EOF
}

run_scene() {
  local scene="$1"
  case "${scene}" in
    foundry)
      "${REPO_ROOT}/scripts/test-foundry.sh"
      ;;
    aml)
      "${REPO_ROOT}/scripts/test-aml-direct.sh"
      ;;
    apim)
      "${REPO_ROOT}/scripts/test-apim.sh"
      ;;
    harmonized)
      "${REPO_ROOT}/scripts/test-harmonized-apim.sh"
      ;;
    context)
      "${REPO_ROOT}/scripts/test-prompt-shields-context.sh"
      ;;
    *)
      ui_error "Unknown scene: ${scene}"
      usage
      exit 2
      ;;
  esac
}

SCENE="${1:-all}"
if [[ "${SCENE}" == "--help" || "${SCENE}" == "-h" ]]; then
  usage
  exit 0
fi

ui_title "Enterprise AI security demo runner"
ui_kv "selected scene" "${SCENE}"
ui_info "No credentials are printed. Every backend call uses Microsoft Entra ID or APIM managed identity."

if [[ "${SCENE}" == "all" ]]; then
  for current_scene in foundry aml apim harmonized context; do
    ui_section "Starting scene: ${current_scene}"
    run_scene "${current_scene}"
  done
else
  run_scene "${SCENE}"
fi

ui_done "Requested demo scene(s) completed."