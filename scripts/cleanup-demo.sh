#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "Clean up the continuously billed demo compute"
ui_warn "This deletes the Azure ML endpoint and its DS3_v2 deployment."
ui_info "Foundry, Content Safety, APIM, Defender and the AML workspace are preserved."
ui_kv "workspace" "${WORKSPACE_NAME}"
ui_kv "endpoint" "${ENDPOINT_NAME}"

ui_step "Delete the Azure ML managed online endpoint"
if az ml online-endpoint show \
  --name "${ENDPOINT_NAME}" \
  --workspace-name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --output none 2>/dev/null; then
  az ml online-endpoint delete \
    --name "${ENDPOINT_NAME}" \
    --workspace-name "${WORKSPACE_NAME}" \
    --resource-group "${RESOURCE_GROUP}" \
    --yes
  ui_ok "Azure ML endpoint deleted."
else
  ui_info "Azure ML endpoint is already absent; nothing to delete."
fi

ui_done "Billed AML compute is no longer running. Shared demo services remain available."