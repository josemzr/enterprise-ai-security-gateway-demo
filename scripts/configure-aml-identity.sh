#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

STORAGE_SCOPE="$(az ml workspace show \
  --name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --query storage_account \
  --output tsv)"
STORAGE_ACCOUNT="${STORAGE_SCOPE##*/}"

ui_title "Configure Azure ML identity-based storage access"
ui_kv "subscription" "${SUBSCRIPTION_ID}"
ui_kv "resource group" "${RESOURCE_GROUP}"
ui_kv "workspace" "${WORKSPACE_NAME}"
ui_kv "storage account" "${STORAGE_ACCOUNT}"

ui_step "Select the Azure subscription"
az account set --subscription "${SUBSCRIPTION_ID}"
ui_ok "Azure subscription selected."

ui_step "Configure Azure ML system datastores to use identity"
az ml workspace update \
  --name "${WORKSPACE_NAME}" \
  --resource-group "${RESOURCE_GROUP}" \
  --system-datastores-auth-mode identity \
  --output none
ui_ok "Shared Key remains disabled; Azure ML uses Microsoft Entra ID."

ui_step "Resolve the signed-in user and storage scope"
USER_OBJECT_ID="$(az ad signed-in-user show --query id --output tsv)"
ui_kv "user object ID" "${USER_OBJECT_ID}"
ui_kv "RBAC scope" "${STORAGE_SCOPE}"

ui_step "Ensure the data-plane roles required to upload model assets"
for role_name in "Storage Blob Data Reader" "Storage Blob Data Contributor"; do
  if ! az role assignment list \
    --assignee "${USER_OBJECT_ID}" \
    --scope "${STORAGE_SCOPE}" \
    --query "[?roleDefinitionName=='${role_name}']" \
    --output tsv | grep -q .; then
    az role assignment create \
      --assignee-object-id "${USER_OBJECT_ID}" \
      --assignee-principal-type User \
      --role "${role_name}" \
      --scope "${STORAGE_SCOPE}" \
      --output none
    ui_ok "Assigned ${role_name}."
  else
    ui_info "Role already present: ${role_name}."
  fi
done

ui_done "Azure ML storage access is identity-based and ready for model uploads."