#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/lib/config.sh"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "Deploy the enterprise AI security gateway demo"
ui_warn "This creates billable Azure resources. Review .env and the cost section in docs/GUIA-DEMO.md first."

for script_name in \
  check-prerequisites.sh \
  provision-base.sh \
  deploy-foundry-model.sh \
  deploy-aml.sh \
  configure-defender.sh \
  configure-apim.sh \
  configure-sentinel.sh; do
  ui_section "Running ${script_name}"
  "${REPO_ROOT}/scripts/${script_name}"
done

ui_done "Deployment completed. Run scripts/run-demo.sh all to validate the scenario."