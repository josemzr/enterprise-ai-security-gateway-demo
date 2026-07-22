#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "Configure Microsoft Defender for AI and AI security posture"
ui_kv "subscription" "${SUBSCRIPTION_ID}"
ui_info "Prompt evidence stays enabled; prompt sharing with Purview stays disabled."

ui_step "Select the Azure subscription"
az account set --subscription "${SUBSCRIPTION_ID}"
ui_ok "Azure subscription selected."

ui_step "Enable Defender CSPM for AI-BOM and posture visibility"
az security pricing create \
  --name CloudPosture \
  --tier Standard \
  --output none
ui_ok "CloudPosture is set to Standard."

ui_step "Enable Defender for AI runtime protection and model scanning"
az security pricing create \
  --name AI \
  --tier Standard \
  --extensions name=AIModelScanner isEnabled=True \
  --extensions name=AIPromptEvidence isEnabled=True \
  --extensions name=AIPromptSharingWithPurview isEnabled=False \
  --output none
ui_ok "Defender for AI extensions were configured."

ui_step "Verify the effective Defender for AI settings"
AI_STATE="$(az security pricing show \
  --name AI \
  --query '{tier:pricingTier,extensions:extensions[].{name:name,enabled:isEnabled,status:operationStatus}}' \
  --output json)"
printf '%s\n' "${AI_STATE}" | jq .

CSPM_STATE="$(az security pricing show \
  --name CloudPosture \
  --query '{tier:pricingTier,freeTrialRemaining:freeTrialRemainingTime}' \
  --output json)"
printf '%s\n' "${CSPM_STATE}" | jq .
ui_done "Defender runtime protection, prompt evidence, CSPM and model scanning are configured."