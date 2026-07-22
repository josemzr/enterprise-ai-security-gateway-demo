#!/usr/bin/env bash

CONFIG_REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

if [[ -f "${CONFIG_REPO_ROOT}/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${CONFIG_REPO_ROOT}/.env"
  set +a
fi

require_config() {
  local variable_name="$1"
  if [[ -z "${!variable_name:-}" ]]; then
    printf 'ERROR Missing %s. Copy .env.example to .env and configure it.\n' "${variable_name}" >&2
    return 1
  fi
}

require_config AZURE_SUBSCRIPTION_ID
require_config AZURE_APIM_PUBLISHER_EMAIL

DERIVED_RESOURCE_SUFFIX="$(printf '%s' "${AZURE_SUBSCRIPTION_ID}" | tr -d '-' | cut -c1-8 | tr '[:upper:]' '[:lower:]')"
AZURE_RESOURCE_SUFFIX="${AZURE_RESOURCE_SUFFIX:-${DERIVED_RESOURCE_SUFFIX}}"

if [[ ! "${AZURE_RESOURCE_SUFFIX}" =~ ^[a-z0-9]{3,16}$ ]]; then
  printf 'ERROR AZURE_RESOURCE_SUFFIX must contain 3-16 lowercase letters or numbers.\n' >&2
  return 1 2>/dev/null || exit 1
fi

SUBSCRIPTION_ID="${AZURE_SUBSCRIPTION_ID}"
REPO_ROOT="${CONFIG_REPO_ROOT}"
RESOURCE_GROUP="${AZURE_RESOURCE_GROUP:-ai-security-demo-rg}"
LOCATION="${AZURE_LOCATION:-swedencentral}"
RESOURCE_SUFFIX="${AZURE_RESOURCE_SUFFIX}"
PUBLISHER_EMAIL="${AZURE_APIM_PUBLISHER_EMAIL}"

WORKSPACE_NAME="${AZURE_ML_WORKSPACE:-aisec-ml-${RESOURCE_SUFFIX}}"
ENDPOINT_NAME="${AZURE_ML_ENDPOINT:-aisec-hf-${RESOURCE_SUFFIX}}"
FOUNDRY_ACCOUNT="${AZURE_FOUNDRY_ACCOUNT:-aisec-foundry-${RESOURCE_SUFFIX}}"
FOUNDRY_PROJECT="${AZURE_FOUNDRY_PROJECT:-ai-security-demo}"
CONTENT_SAFETY_ACCOUNT="${AZURE_CONTENT_SAFETY_ACCOUNT:-aisec-cs-${RESOURCE_SUFFIX}}"
APIM_NAME="${AZURE_APIM_NAME:-aisec-apim-${RESOURCE_SUFFIX}}"
LOG_ANALYTICS_WORKSPACE="${AZURE_LOG_ANALYTICS_WORKSPACE:-aisec-logs-${RESOURCE_SUFFIX}}"

FOUNDRY_DEPLOYMENT="${AZURE_FOUNDRY_DEPLOYMENT:-gpt-4-1-security}"
FOUNDRY_MODEL="${AZURE_FOUNDRY_MODEL:-gpt-4.1}"
FOUNDRY_MODEL_VERSION="${AZURE_FOUNDRY_MODEL_VERSION:-2025-04-14}"
FOUNDRY_SKU="${AZURE_FOUNDRY_SKU:-DataZoneStandard}"
FOUNDRY_CAPACITY="${AZURE_FOUNDRY_CAPACITY:-10}"
AML_INSTANCE_TYPE="${AZURE_ML_INSTANCE_TYPE:-Standard_DS3_v2}"
ALERT_MINIMUM_REQUESTS="${SENTINEL_ALERT_MINIMUM_REQUESTS:-3}"