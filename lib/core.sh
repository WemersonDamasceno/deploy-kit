#!/bin/bash

# ==========================================
# Flutter Deploy Kit - Core
# ==========================================

# Só usa cores quando a saída é um terminal (evita lixo em pipes/CI).
if [[ -t 1 ]]; then
  FDK_GREEN='\033[0;32m'
  FDK_RED='\033[0;31m'
  FDK_YELLOW='\033[0;33m'
  FDK_BLUE='\033[0;34m'
  FDK_RESET='\033[0m'
else
  FDK_GREEN=''
  FDK_RED=''
  FDK_YELLOW=''
  FDK_BLUE=''
  FDK_RESET=''
fi

fdk_info() {
  printf "${FDK_BLUE}[INFO]${FDK_RESET} %s\n" "$1"
}

fdk_success() {
  printf "${FDK_GREEN}[OK]${FDK_RESET} %s\n" "$1"
}

fdk_warning() {
  printf "${FDK_YELLOW}[WARN]${FDK_RESET} %s\n" "$1"
}

fdk_error() {
  printf "${FDK_RED}[ERROR]${FDK_RESET} %s\n" "$1"
}

fdk_section() {
  printf "\n${FDK_BLUE}========== %s ==========${FDK_RESET}\n" "$1"
}

fdk_command_exists() {
  command -v "$1" >/dev/null 2>&1
}

# Lê o campo "name" de um pubspec.yaml, ignorando aspas e comentários.
fdk_project_name() {
  local pubspec="${1:-pubspec.yaml}"

  [[ -f "$pubspec" ]] || return 1

  awk '/^name:/ {
    sub(/^name:[[:space:]]*/, "")
    sub(/[[:space:]]*#.*$/, "")
    gsub(/["\047]/, "")
    sub(/[[:space:]]+$/, "")
    print
    exit
  }' "$pubspec"
}

# Verifica um comando e atualiza os contadores do caller (escopo dinâmico
# do bash): checks_passed, checks_warning e checks_failed.
fdk_check_command() {
  local command_name="$1"
  local required="${2:-false}"

  if fdk_command_exists "$command_name"; then
    fdk_success "$command_name: $(command -v "$command_name")"
    checks_passed=$((checks_passed + 1))
  elif [[ "$required" == "true" ]]; then
    fdk_error "$command_name não encontrado"
    checks_failed=$((checks_failed + 1))
  else
    fdk_warning "$command_name não encontrado"
    checks_warning=$((checks_warning + 1))
  fi
}

# Carrega .flutter-deploy/config sem executá-lo (apenas chaves conhecidas).
# Define FDK_CONFIG_APP_DIR e FDK_CONFIG_OUTPUT_DIR (vazios quando ausentes).
fdk_config_load() {
  local config_file="${1:-.flutter-deploy/config}"

  FDK_CONFIG_APP_DIR=""
  FDK_CONFIG_OUTPUT_DIR=""

  [[ -f "$config_file" ]] || return 1

  local line key value
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "${line//[[:space:]]/}" ]] && continue
    [[ "$line" =~ ^[[:space:]]*# ]] && continue

    key="${line%%=*}"
    value="${line#*=}"
    key="${key//[[:space:]]/}"

    # Remove espaços e aspas externas.
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    value="${value%\"}"
    value="${value#\"}"

    case "$key" in
      APP_DIR)    FDK_CONFIG_APP_DIR="$value" ;;
      OUTPUT_DIR) FDK_CONFIG_OUTPUT_DIR="$value" ;;
    esac
  done < "$config_file"

  return 0
}
