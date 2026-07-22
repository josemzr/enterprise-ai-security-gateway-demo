#!/usr/bin/env bash
set -euo pipefail

MODEL_NAME="smollm2-360m-instruct"
MODEL_VERSION="2"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "Deploy the Hugging Face model to Azure ML CPU compute"
ui_kv "workspace" "${WORKSPACE_NAME}"
ui_kv "model asset" "${MODEL_NAME}:${MODEL_VERSION}"
ui_kv "endpoint" "${ENDPOINT_NAME}"
ui_kv "compute" "${AML_INSTANCE_TYPE} (CPU)"
ui_info "This endpoint owns the continuously billed compute for the demo."

ui_step "Prepare identity-based access to the AML storage account"
"${REPO_ROOT}/scripts/configure-aml-identity.sh"

ui_step "Ensure the pinned Hugging Face model exists locally"
if [[ ! -s "${REPO_ROOT}/aml/model/model.safetensors" || ! -s "${REPO_ROOT}/aml/model/config.json" ]]; then
  ui_warn "Local model files are missing; downloading approximately 727 MB."
  "${REPO_ROOT}/scripts/download-model.sh"
else
  ui_info "Local model weights and config.json already exist."
fi

ui_step "Register or reuse the Azure ML model asset"
if ! az ml model show \
  --name "${MODEL_NAME}" \
  --version "${MODEL_VERSION}" \
  --workspace-name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --output none 2>/dev/null; then
  az ml model create \
    --file "${REPO_ROOT}/aml/model.yml" \
    --workspace-name "${WORKSPACE_NAME}" \
    --resource-group "${RESOURCE_GROUP}" \
    --output none
  ui_ok "Registered ${MODEL_NAME}:${MODEL_VERSION}."
else
  ui_info "Model asset already exists: ${MODEL_NAME}:${MODEL_VERSION}."
fi

ui_step "Create or reuse the managed online endpoint"
if ! az ml online-endpoint show \
  --name "${ENDPOINT_NAME}" \
  --workspace-name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --output none 2>/dev/null; then
  az ml online-endpoint create \
    --file "${REPO_ROOT}/aml/endpoint.yml" \
    --set name="${ENDPOINT_NAME}" \
    --workspace-name "${WORKSPACE_NAME}" \
    --resource-group "${RESOURCE_GROUP}" \
    --output none
  ui_ok "Created endpoint ${ENDPOINT_NAME}."
else
  ui_info "Endpoint already exists: ${ENDPOINT_NAME}."
fi

ui_step "Create or update deployment blue"
if az ml online-deployment show \
  --name blue \
  --endpoint-name "${ENDPOINT_NAME}" \
  --workspace-name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --output none 2>/dev/null; then
  az ml online-deployment update \
    --file "${REPO_ROOT}/aml/deployment.yml" \
    --set endpoint_name="${ENDPOINT_NAME}" instance_type="${AML_INSTANCE_TYPE}" \
    --workspace-name "${WORKSPACE_NAME}" \
    --resource-group "${RESOURCE_GROUP}" \
    --output none
  ui_ok "Updated deployment blue."
else
  az ml online-deployment create \
    --file "${REPO_ROOT}/aml/deployment.yml" \
    --set endpoint_name="${ENDPOINT_NAME}" instance_type="${AML_INSTANCE_TYPE}" \
    --workspace-name "${WORKSPACE_NAME}" \
    --resource-group "${RESOURCE_GROUP}" \
    --output none
  ui_ok "Created deployment blue."
fi

ui_step "Route 100 percent of endpoint traffic to deployment blue"
az ml online-endpoint update \
  --name "${ENDPOINT_NAME}" \
  --workspace-name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --traffic 'blue=100' \
  --output none
ui_ok "Traffic assignment: blue=100."

ui_step "Verify the final deployment state"
DEPLOYMENT_STATE="$(az ml online-deployment show \
  --name blue \
  --endpoint-name "${ENDPOINT_NAME}" \
  --workspace-name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --query '{state:provisioning_state,model:model,instanceType:instance_type,instanceCount:instance_count}' \
  --output json)"
printf '%s\n' "${DEPLOYMENT_STATE}" | jq .
ui_done "Azure ML CPU deployment is ready for inference."