#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL_DIR="${REPO_ROOT}/aml/model"
MODEL_ID="HuggingFaceTB/SmolLM2-360M-Instruct"
REVISION="a10cc1512eabd3dde888204e902eca88bddb4951"
source "${REPO_ROOT}/scripts/lib/demo-ui.sh"

ui_title "Download the CPU-friendly Hugging Face model"
ui_kv "model" "${MODEL_ID}"
ui_kv "fixed revision" "${REVISION}"
ui_kv "destination" "${MODEL_DIR}"
ui_info "Only inference files are downloaded. Model weights stay outside Git."

ui_step "Create the isolated Python environment"
python3 -m venv "${REPO_ROOT}/.venv"
"${REPO_ROOT}/.venv/bin/pip" install --quiet huggingface_hub
ui_ok "Hugging Face CLI is available in .venv."

ui_step "Download the pinned model files"
"${REPO_ROOT}/.venv/bin/hf" download "${MODEL_ID}" \
  --revision "${REVISION}" \
  --local-dir "${MODEL_DIR}" \
  config.json \
  generation_config.json \
  model.safetensors \
  tokenizer.json \
  tokenizer_config.json \
  special_tokens_map.json \
  merges.txt \
  vocab.json \
  README.md

ui_step "Remove the local Hugging Face transfer cache"
rm -rf "${MODEL_DIR}/.cache"
ui_ok "Transfer metadata removed; inference files retained."

ui_done "Model downloaded to ${MODEL_DIR}."