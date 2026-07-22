#!/usr/bin/env bash
set -euo pipefail

HF_API_ID="hf-chat"
FOUNDRY_API_ID="foundry-chat"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "Configure APIM as the shared corporate AI gateway"
ui_kv "APIM" "${APIM_NAME}"
ui_kv "Content Safety" "${CONTENT_SAFETY_ACCOUNT}"
ui_kv "Foundry backend" "${FOUNDRY_ACCOUNT}"
ui_kv "Azure ML backend" "${ENDPOINT_NAME}"
ui_kv "Log Analytics" "${LOG_ANALYTICS_WORKSPACE}"
ui_info "Both public routes will accept the same OpenAI-compatible request contract."

ui_step "Select the Azure subscription and resolve resource identities"
az account set --subscription "${SUBSCRIPTION_ID}"

APIM_ID="$(az apim show --name "${APIM_NAME}" --resource-group "${RESOURCE_GROUP}" --query id --output tsv)"
APIM_PRINCIPAL_ID="$(az apim show --name "${APIM_NAME}" --resource-group "${RESOURCE_GROUP}" --query identity.principalId --output tsv)"
CONTENT_SAFETY_ID="$(az cognitiveservices account show --name "${CONTENT_SAFETY_ACCOUNT}" --resource-group "${RESOURCE_GROUP}" --query id --output tsv)"
FOUNDRY_ID="$(az cognitiveservices account show --name "${FOUNDRY_ACCOUNT}" --resource-group "${RESOURCE_GROUP}" --query id --output tsv)"
FOUNDRY_ENDPOINT="$(az cognitiveservices account show --name "${FOUNDRY_ACCOUNT}" --resource-group "${RESOURCE_GROUP}" --query properties.endpoint --output tsv)"
FOUNDRY_ORIGIN="${FOUNDRY_ENDPOINT%/}"
AML_ENDPOINT_ID="$(az ml online-endpoint show --name "${ENDPOINT_NAME}" --workspace-name "${WORKSPACE_NAME}" --resource-group "${RESOURCE_GROUP}" --query id --output tsv)"
AML_SCORING_URI="$(az ml online-endpoint show --name "${ENDPOINT_NAME}" --workspace-name "${WORKSPACE_NAME}" --resource-group "${RESOURCE_GROUP}" --query scoring_uri --output tsv)"
AML_ORIGIN="${AML_SCORING_URI%/score}"
LAW_ID="$(az monitor log-analytics workspace show --name "${LOG_ANALYTICS_WORKSPACE}" --resource-group "${RESOURCE_GROUP}" --query id --output tsv)"
ui_kv "APIM principal ID" "${APIM_PRINCIPAL_ID}"
ui_kv "AML origin" "${AML_ORIGIN}"
ui_kv "Foundry origin" "${FOUNDRY_ORIGIN}"

ensure_role() {
  local role_name="$1"
  local scope="$2"
  if ! az role assignment list \
    --assignee "${APIM_PRINCIPAL_ID}" \
    --scope "${scope}" \
    --query "[?roleDefinitionName=='${role_name}']" \
    --output tsv | grep -q .; then
    az role assignment create \
      --assignee-object-id "${APIM_PRINCIPAL_ID}" \
      --assignee-principal-type ServicePrincipal \
      --role "${role_name}" \
      --scope "${scope}" \
      --output none
    ui_ok "Assigned ${role_name}."
  else
    ui_info "Role already present: ${role_name}."
  fi
}

ui_step "Ensure APIM can call Content Safety, Foundry and Azure ML"
ensure_role "Cognitive Services User" "${CONTENT_SAFETY_ID}"
ensure_role "Cognitive Services OpenAI User" "${FOUNDRY_ID}"
ensure_role "AzureML Data Scientist" "${AML_ENDPOINT_ID}"

ui_step "Configure the Content Safety backend"
CONTENT_SAFETY_BACKEND_BODY="$(mktemp)"
jq -n --arg url "https://${CONTENT_SAFETY_ACCOUNT}.cognitiveservices.azure.com" \
  '{properties:{title:"AI security demo Content Safety",description:"Azure AI Content Safety called by APIM policies",protocol:"http",url:$url}}' \
  > "${CONTENT_SAFETY_BACKEND_BODY}"
az rest \
  --method put \
  --url "https://management.azure.com${APIM_ID}/backends/content-safety-backend?api-version=2024-05-01" \
  --body "@${CONTENT_SAFETY_BACKEND_BODY}" \
  --output none
ui_ok "Content Safety backend configured with APIM managed identity."

HF_API_BODY="$(mktemp)"
FOUNDRY_API_BODY="$(mktemp)"
OPERATION_BODY="$(mktemp)"
POLICY_BODY="$(mktemp)"
FOUNDRY_POLICY_BODY="$(mktemp)"
HF_POLICY_RENDERED="$(mktemp)"
FOUNDRY_POLICY_RENDERED="$(mktemp)"
trap 'rm -f "${CONTENT_SAFETY_BACKEND_BODY}" "${HF_API_BODY}" "${FOUNDRY_API_BODY}" "${OPERATION_BODY}" "${POLICY_BODY}" "${FOUNDRY_POLICY_BODY}" "${HF_POLICY_RENDERED}" "${FOUNDRY_POLICY_RENDERED}"' EXIT

jq -n --arg serviceUrl "${AML_ORIGIN}" '{properties:{displayName:"Hugging Face chat with corporate guardrails",path:"hf",protocols:["https"],serviceUrl:$serviceUrl,subscriptionRequired:false}}' > "${HF_API_BODY}"
jq -n --arg serviceUrl "${FOUNDRY_ORIGIN}" '{properties:{displayName:"Foundry chat with corporate guardrails",path:"foundry",protocols:["https"],serviceUrl:$serviceUrl,subscriptionRequired:false}}' > "${FOUNDRY_API_BODY}"
jq -n '{properties:{displayName:"Chat completions",method:"POST",urlTemplate:"/chat/completions",templateParameters:[],responses:[]}}' > "${OPERATION_BODY}"

ui_step "Publish the two harmonized chat APIs"
az rest --method put --url "https://management.azure.com${APIM_ID}/apis/${HF_API_ID}?api-version=2024-05-01" --body "@${HF_API_BODY}" --output none
az rest --method put --url "https://management.azure.com${APIM_ID}/apis/${HF_API_ID}/operations/chat-completions?api-version=2024-05-01" --body "@${OPERATION_BODY}" --output none
az rest --method put --url "https://management.azure.com${APIM_ID}/apis/${FOUNDRY_API_ID}?api-version=2024-05-01" --body "@${FOUNDRY_API_BODY}" --output none
az rest --method put --url "https://management.azure.com${APIM_ID}/apis/${FOUNDRY_API_ID}/operations/chat-completions?api-version=2024-05-01" --body "@${OPERATION_BODY}" --output none
ui_ok "Published /hf/chat/completions and /foundry/chat/completions."

sed "s/__CONTENT_SAFETY_ACCOUNT__/${CONTENT_SAFETY_ACCOUNT}/g" "${REPO_ROOT}/apim/hf-policy.xml" > "${HF_POLICY_RENDERED}"
sed -e "s/__CONTENT_SAFETY_ACCOUNT__/${CONTENT_SAFETY_ACCOUNT}/g" \
  -e "s/__FOUNDRY_DEPLOYMENT__/${FOUNDRY_DEPLOYMENT}/g" \
  "${REPO_ROOT}/apim/foundry-policy.xml" > "${FOUNDRY_POLICY_RENDERED}"

jq -n --rawfile policy "${HF_POLICY_RENDERED}" \
  '{properties:{format:"rawxml",value:$policy}}' > "${POLICY_BODY}"
jq -n --rawfile policy "${FOUNDRY_POLICY_RENDERED}" \
  '{properties:{format:"rawxml",value:$policy}}' > "${FOUNDRY_POLICY_BODY}"

ui_step "Apply the shared inbound and outbound guardrail policies"
az rest \
  --method put \
  --url "https://management.azure.com${APIM_ID}/apis/${HF_API_ID}/policies/policy?api-version=2024-05-01" \
  --body "@${POLICY_BODY}" \
  --output-file /dev/null

az rest \
  --method put \
  --url "https://management.azure.com${APIM_ID}/apis/${FOUNDRY_API_ID}/policies/policy?api-version=2024-05-01" \
  --body "@${FOUNDRY_POLICY_BODY}" \
  --output-file /dev/null
ui_ok "Prompt Shields, harm thresholds and response moderation are active on both APIs."

ui_step "Send only APIM gateway security logs to Log Analytics"
az monitor diagnostic-settings create \
  --name apim-to-log-analytics \
  --resource "${APIM_ID}" \
  --workspace "${LAW_ID}" \
  --export-to-resource-specific true \
  --logs '[{"category":"GatewayLogs","enabled":true}]' \
  --output none
ui_ok "GatewayLogs are connected to ${LOG_ANALYTICS_WORKSPACE}; unused log categories and metric export stay disabled."

ui_section "Guarded public endpoints"
ui_kv "Azure ML" "https://${APIM_NAME}.azure-api.net/hf/chat/completions"
ui_kv "Foundry" "https://${APIM_NAME}.azure-api.net/foundry/chat/completions"
ui_done "APIM now exposes one governed experience across both model platforms."