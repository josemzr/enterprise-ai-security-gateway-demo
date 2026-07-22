#!/usr/bin/env bash

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  UI_RESET=$'\033[0m'
  UI_BOLD=$'\033[1m'
  UI_DIM=$'\033[2m'
  UI_RED=$'\033[31m'
  UI_GREEN=$'\033[32m'
  UI_YELLOW=$'\033[33m'
  UI_BLUE=$'\033[34m'
  UI_CYAN=$'\033[36m'
else
  UI_RESET=""
  UI_BOLD=""
  UI_DIM=""
  UI_RED=""
  UI_GREEN=""
  UI_YELLOW=""
  UI_BLUE=""
  UI_CYAN=""
fi

UI_STEP=0

ui_rule() {
  printf '%s\n' '----------------------------------------------------------------'
}

ui_title() {
  printf '\n%s%s%s\n' "${UI_BOLD}${UI_BLUE}" "$1" "${UI_RESET}"
  ui_rule
}

ui_section() {
  printf '\n%s%s%s\n' "${UI_BOLD}${UI_CYAN}" "$1" "${UI_RESET}"
}

ui_step() {
  UI_STEP=$((UI_STEP + 1))
  printf '\n%s[%02d]%s %s\n' "${UI_BOLD}${UI_BLUE}" "${UI_STEP}" "${UI_RESET}" "$1"
}

ui_info() {
  printf '%sINFO%s  %s\n' "${UI_CYAN}" "${UI_RESET}" "$1"
}

ui_ok() {
  printf '%sPASS%s  %s\n' "${UI_GREEN}${UI_BOLD}" "${UI_RESET}" "$1"
}

ui_warn() {
  printf '%sWARN%s  %s\n' "${UI_YELLOW}${UI_BOLD}" "${UI_RESET}" "$1"
}

ui_error() {
  printf '%sERROR%s %s\n' "${UI_RED}${UI_BOLD}" "${UI_RESET}" "$1" >&2
}

ui_kv() {
  printf '  %s%-18s%s %s\n' "${UI_DIM}" "$1" "${UI_RESET}" "$2"
}

ui_http_status() {
  local status_code="$1"
  local expected_behavior="${2:-}"
  local color="${UI_RED}"
  local label="ERROR"

  if [[ "${status_code}" =~ ^2 ]]; then
    color="${UI_GREEN}"
    label="ALLOWED"
  elif [[ "${status_code}" == "400" || "${status_code}" == "403" ]]; then
    color="${UI_YELLOW}"
    label="BLOCKED"
  fi

  printf '%s%sHTTP %s - %s%s' "${color}${UI_BOLD}" "${label}: " "${status_code}" "${expected_behavior}" "${UI_RESET}"
  printf '\n'
}

ui_show_prompt() {
  local request_file="$1"

  printf '%sRequest payload%s\n' "${UI_BOLD}" "${UI_RESET}"
  if command -v jq >/dev/null 2>&1; then
    jq -r '.messages[]? | "  [" + (.role | ascii_upcase) + "] " + .content' "${request_file}"
    local max_tokens
    max_tokens="$(jq -r '.max_completion_tokens // .max_tokens // "default"' "${request_file}")"
    local temperature
    temperature="$(jq -r '.temperature // "default"' "${request_file}")"
    ui_kv "max tokens" "${max_tokens}"
    ui_kv "temperature" "${temperature}"
  else
    cat "${request_file}"
  fi
}

ui_show_response_summary() {
  local response_file="$1"

  if ! command -v jq >/dev/null 2>&1 || ! jq empty "${response_file}" 2>/dev/null; then
    cat "${response_file}"
    return
  fi

  local model
  model="$(jq -r '.model // empty' "${response_file}")"
  local content
  content="$(jq -r '.choices[0].message.content // empty' "${response_file}")"
  local error_code
  error_code="$(jq -r '.error.code // empty' "${response_file}")"
  local message
  message="$(jq -r '.error.message // .message // empty' "${response_file}")"

  [[ -n "${model}" ]] && ui_kv "model" "${model}"
  [[ -n "${content}" ]] && ui_kv "response" "${content}"
  [[ -n "${error_code}" ]] && ui_kv "error code" "${error_code}"
  [[ -n "${message}" ]] && ui_kv "message" "${message}"

  local jailbreak
  jailbreak="$(jq -r '.error.innererror.content_filter_result.jailbreak.detected // .prompt_filter_results[0].content_filter_results.jailbreak.detected // empty' "${response_file}")"
  [[ -n "${jailbreak}" ]] && ui_kv "jailbreak detected" "${jailbreak}"

  local total_tokens
  total_tokens="$(jq -r '.usage.total_tokens // empty' "${response_file}")"
  [[ -n "${total_tokens}" ]] && ui_kv "total tokens" "${total_tokens}"

  return 0
}

ui_elapsed() {
  local started_at="$1"
  local finished_at
  finished_at="$(date +%s)"
  ui_kv "duration" "$((finished_at - started_at))s"
}

ui_done() {
  printf '\n'
  ui_rule
  ui_ok "$1"
}