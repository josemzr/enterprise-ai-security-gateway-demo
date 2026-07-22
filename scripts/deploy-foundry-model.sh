#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

DEPLOYMENT_NAME="${FOUNDRY_DEPLOYMENT}"

ui_title "Deploy the Foundry model used for native Defender coverage"
ui_kv "Foundry account" "${FOUNDRY_ACCOUNT}"
ui_kv "deployment" "${DEPLOYMENT_NAME}"
ui_kv "model" "${FOUNDRY_MODEL} (${FOUNDRY_MODEL_VERSION})"
ui_kv "SKU" "${FOUNDRY_SKU}, capacity ${FOUNDRY_CAPACITY}"

ui_step "Create or reuse the model deployment"
if ! az cognitiveservices account deployment show \
  --name "${FOUNDRY_ACCOUNT}" \
  --resource-group "${RESOURCE_GROUP}" \
  --deployment-name "${DEPLOYMENT_NAME}" \
  --output none 2>/dev/null; then
  az cognitiveservices account deployment create \
    --name "${FOUNDRY_ACCOUNT}" \
    --resource-group "${RESOURCE_GROUP}" \
    --deployment-name "${DEPLOYMENT_NAME}" \
    --model-name "${FOUNDRY_MODEL}" \
    --model-version "${FOUNDRY_MODEL_VERSION}" \
    --model-format OpenAI \
    --sku-name "${FOUNDRY_SKU}" \
    --sku-capacity "${FOUNDRY_CAPACITY}" \
    --output none
  ui_ok "Foundry model deployment created."
else
  ui_info "Foundry model deployment already exists; reusing it."
fi

ui_step "Verify model, SKU and native responsible AI policy"
DEPLOYMENT_STATE="$(az cognitiveservices account deployment show \
  --name "${FOUNDRY_ACCOUNT}" \
  --resource-group "${RESOURCE_GROUP}" \
  --deployment-name "${DEPLOYMENT_NAME}" \
  --query '{state:properties.provisioningState,model:properties.model.name,version:properties.model.version,raiPolicy:properties.raiPolicyName,sku:sku.name,capacity:sku.capacity}' \
  --output json)"
printf '%s\n' "${DEPLOYMENT_STATE}" | jq .
ui_done "Foundry deployment is ready for direct and APIM tests."