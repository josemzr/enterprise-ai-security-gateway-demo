#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
TEMPLATE_FILE="${REPO_ROOT}/infra/sentinel.bicep"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "Configure Microsoft Sentinel for APIM AI security events"
ui_kv "subscription" "${SUBSCRIPTION_ID}"
ui_kv "resource group" "${RESOURCE_GROUP}"
ui_kv "workspace" "${LOG_ANALYTICS_WORKSPACE}"
ui_kv "alert threshold" "${ALERT_MINIMUM_REQUESTS} blocks per API/client in 10 minutes"
ui_info "Isolated Content Safety blocks remain searchable telemetry; repeated activity becomes a Medium-severity incident."

ui_step "Select the Azure subscription"
az account set --subscription "${SUBSCRIPTION_ID}"
ui_ok "Azure subscription selected."

ui_step "Register the Microsoft Sentinel resource providers"
az provider register --namespace Microsoft.SecurityInsights --wait
az provider register --namespace Microsoft.OperationsManagement --wait
ui_ok "Microsoft.SecurityInsights and Microsoft.OperationsManagement are registered."

ui_step "Preview and deploy Sentinel onboarding"
az deployment group what-if \
  --name sentinel-onboarding \
  --resource-group "${RESOURCE_GROUP}" \
  --template-file "${TEMPLATE_FILE}" \
  --parameters workspaceName="${LOG_ANALYTICS_WORKSPACE}" deployAlertRule=false alertMinimumRequests="${ALERT_MINIMUM_REQUESTS}" \
  --result-format ResourceIdOnly
az deployment group create \
  --name sentinel-onboarding \
  --resource-group "${RESOURCE_GROUP}" \
  --template-file "${TEMPLATE_FILE}" \
  --parameters workspaceName="${LOG_ANALYTICS_WORKSPACE}" deployAlertRule=false alertMinimumRequests="${ALERT_MINIMUM_REQUESTS}" \
  --output none
ui_ok "The Log Analytics workspace is onboarded to Microsoft Sentinel."

ui_step "Preview and deploy the APIM Content Safety analytics rule"
az deployment group what-if \
  --name sentinel-apim-content-safety \
  --resource-group "${RESOURCE_GROUP}" \
  --template-file "${TEMPLATE_FILE}" \
  --parameters workspaceName="${LOG_ANALYTICS_WORKSPACE}" deployAlertRule=true alertRuleEnabled=true alertMinimumRequests="${ALERT_MINIMUM_REQUESTS}" \
  --result-format ResourceIdOnly
az deployment group create \
  --name sentinel-apim-content-safety \
  --resource-group "${RESOURCE_GROUP}" \
  --template-file "${TEMPLATE_FILE}" \
  --parameters workspaceName="${LOG_ANALYTICS_WORKSPACE}" deployAlertRule=true alertRuleEnabled=true alertMinimumRequests="${ALERT_MINIMUM_REQUESTS}" \
  --output none
ui_ok "The APIM Content Safety analytics rule is enabled."

ui_step "Verify the effective rule settings"
ALERT_RULE_ID="$(az deployment group show \
  --name sentinel-apim-content-safety \
  --resource-group "${RESOURCE_GROUP}" \
  --query properties.outputs.alertRuleResourceId.value \
  --output tsv)"
az rest \
  --method get \
  --url "https://management.azure.com${ALERT_RULE_ID}?api-version=2025-09-01" \
  --query '{name:properties.displayName,enabled:properties.enabled,severity:properties.severity,frequency:properties.queryFrequency,period:properties.queryPeriod,createIncident:properties.incidentConfiguration.createIncident}' \
  --output json

ui_done "Sentinel onboarding and the APIM-to-SOC detection bridge are configured."