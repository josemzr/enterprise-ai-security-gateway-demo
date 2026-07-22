#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "Check local and Azure prerequisites"

ui_step "Check required local commands"
for command_name in az jq curl python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    ui_error "Missing required command: ${command_name}"
    exit 1
  fi
  ui_ok "Found ${command_name}."
done

ui_step "Verify Azure authentication and subscription access"
az account show --output none
az account set --subscription "${SUBSCRIPTION_ID}"
ui_kv "subscription" "$(az account show --query name --output tsv)"
ui_kv "signed-in user" "$(az account show --query user.name --output tsv)"
ui_ok "Azure CLI authentication is ready."

ui_step "Install or update the Azure ML CLI extension"
az extension add --name ml --upgrade --yes --output none
ui_ok "Azure ML CLI extension is ready."

ui_step "Verify required resource providers"
for provider in Microsoft.CognitiveServices Microsoft.ApiManagement Microsoft.MachineLearningServices Microsoft.OperationalInsights Microsoft.SecurityInsights Microsoft.OperationsManagement; do
  az provider register --namespace "${provider}" --wait
  ui_ok "${provider} is registered."
done

ui_done "Prerequisites are satisfied."