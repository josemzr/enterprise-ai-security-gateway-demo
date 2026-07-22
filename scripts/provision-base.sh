#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "Provision the shared Azure services for the demo"
ui_kv "subscription" "${SUBSCRIPTION_ID}"
ui_kv "resource group" "${RESOURCE_GROUP}"
ui_kv "region" "${LOCATION}"
ui_info "The script is idempotent: existing resources are reused."

ui_step "Select the Azure subscription"
az account set --subscription "${SUBSCRIPTION_ID}"
ui_ok "Azure subscription selected."

ui_step "Create or reuse the resource group"
az group create \
  --name "${RESOURCE_GROUP}" \
  --location "${LOCATION}" \
  --output none
ui_ok "Resource group ${RESOURCE_GROUP} is ready."

ui_step "Create or reuse Log Analytics"
if ! az monitor log-analytics workspace show \
  --name "${LOG_ANALYTICS_WORKSPACE}" \
  --resource-group "${RESOURCE_GROUP}" \
  --output none 2>/dev/null; then
  az monitor log-analytics workspace create \
    --name "${LOG_ANALYTICS_WORKSPACE}" \
    --resource-group "${RESOURCE_GROUP}" \
    --location "${LOCATION}" \
    --output none
  ui_ok "Created Log Analytics workspace ${LOG_ANALYTICS_WORKSPACE}."
else
  ui_info "Log Analytics workspace already exists: ${LOG_ANALYTICS_WORKSPACE}."
fi

ui_step "Create or reuse the Azure ML workspace"
if ! az ml workspace show \
  --name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --output none 2>/dev/null; then
  az ml workspace create \
    --name "${WORKSPACE_NAME}" \
    --resource-group "${RESOURCE_GROUP}" \
    --location "${LOCATION}" \
    --output none
  ui_ok "Created Azure ML workspace ${WORKSPACE_NAME}."
else
  ui_info "Azure ML workspace already exists: ${WORKSPACE_NAME}."
fi

ui_step "Create or reuse the Microsoft Foundry account"
if ! az cognitiveservices account show \
  --name "${FOUNDRY_ACCOUNT}" \
  --resource-group "${RESOURCE_GROUP}" \
  --output none 2>/dev/null; then
  az cognitiveservices account create \
    --name "${FOUNDRY_ACCOUNT}" \
    --resource-group "${RESOURCE_GROUP}" \
    --kind AIServices \
    --sku S0 \
    --location "${LOCATION}" \
    --custom-domain "${FOUNDRY_ACCOUNT}" \
    --allow-project-management \
    --yes \
    --output none
  ui_ok "Created Foundry account ${FOUNDRY_ACCOUNT}."
else
  ui_info "Foundry account already exists: ${FOUNDRY_ACCOUNT}."
fi

ui_step "Create or reuse the Foundry project"
if ! az cognitiveservices account project show \
  --name "${FOUNDRY_ACCOUNT}" \
  --resource-group "${RESOURCE_GROUP}" \
  --project-name "${FOUNDRY_PROJECT}" \
  --output none 2>/dev/null; then
  az cognitiveservices account project create \
    --name "${FOUNDRY_ACCOUNT}" \
    --resource-group "${RESOURCE_GROUP}" \
    --project-name "${FOUNDRY_PROJECT}" \
    --location "${LOCATION}" \
    --output none
  ui_ok "Created Foundry project ${FOUNDRY_PROJECT}."
else
  ui_info "Foundry project already exists: ${FOUNDRY_PROJECT}."
fi

ui_step "Create or reuse Azure AI Content Safety"
if ! az cognitiveservices account show \
  --name "${CONTENT_SAFETY_ACCOUNT}" \
  --resource-group "${RESOURCE_GROUP}" \
  --output none 2>/dev/null; then
  az cognitiveservices account create \
    --name "${CONTENT_SAFETY_ACCOUNT}" \
    --resource-group "${RESOURCE_GROUP}" \
    --kind ContentSafety \
    --sku S0 \
    --location "${LOCATION}" \
    --custom-domain "${CONTENT_SAFETY_ACCOUNT}" \
    --yes \
    --output none
  ui_ok "Created Content Safety resource ${CONTENT_SAFETY_ACCOUNT}."
else
  ui_info "Content Safety resource already exists: ${CONTENT_SAFETY_ACCOUNT}."
fi

ui_step "Create or reuse API Management"
if ! az apim show \
  --name "${APIM_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --output none 2>/dev/null; then
  az apim create \
    --name "${APIM_NAME}" \
    --resource-group "${RESOURCE_GROUP}" \
    --location "${LOCATION}" \
    --publisher-email "${PUBLISHER_EMAIL}" \
    --publisher-name "AI Security Demo" \
    --sku-name Developer \
    --sku-capacity 1 \
    --enable-managed-identity true \
    --output none
  ui_ok "Created APIM Developer instance ${APIM_NAME}."
else
  ui_info "APIM instance already exists: ${APIM_NAME}."
fi

ui_section "Provisioned topology"
ui_kv "Foundry account" "${FOUNDRY_ACCOUNT}"
ui_kv "Foundry project" "${FOUNDRY_PROJECT}"
ui_kv "Content Safety" "${CONTENT_SAFETY_ACCOUNT}"
ui_kv "API Management" "${APIM_NAME}"
ui_kv "Azure ML" "${WORKSPACE_NAME}"
ui_kv "Log Analytics" "${LOG_ANALYTICS_WORKSPACE}"
ui_done "Shared Azure services are ready."