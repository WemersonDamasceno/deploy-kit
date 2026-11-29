#!/bin/bash

# ==========================================
# Flutter Deploy Kit - Core
# ==========================================

# Só usa cores quando a saída é um terminal (evita lixo em pipes).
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

# Garante que o fastlane está instalado. Tenta instalar via gem se ausente.
# Retorna 0 se fastlane estiver disponível após a tentativa.
fdk_ensure_fastlane() {
  if fdk_command_exists fastlane; then
    return 0
  fi

  fdk_warning "fastlane não encontrado. Tentando instalar..."

  # Tenta via Homebrew no macOS (mais rápido e confiável)
  if [[ "$(uname -s)" == "Darwin" ]] && fdk_command_exists brew; then
    fdk_info "Instalando fastlane via Homebrew..."
    if brew install fastlane; then
      fdk_success "fastlane instalado com sucesso via Homebrew."
      return 0
    fi
    fdk_warning "Falha ao instalar via Homebrew, tentando via gem..."
  fi

  # Fallback: gem install (requer Ruby e gem)
  if fdk_command_exists gem; then
    fdk_info "Instalando fastlane via gem..."
    if gem install fastlane --no-document; then
      fdk_success "fastlane instalado com sucesso via gem."
      return 0
    fi
    fdk_error "Falha ao instalar fastlane via gem."
    return 1
  fi

  fdk_error "Nem Homebrew nem gem estão disponíveis para instalar fastlane."
  fdk_info "Instale manualmente: brew install fastlane (macOS) ou gem install fastlane"
  return 1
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
# Define as variáveis FDK_CONFIG_* (vazias quando ausentes).
fdk_config_load() {
  local config_file="${1:-.flutter-deploy/config}"

  FDK_CONFIG_APP_DIR=""
  FDK_CONFIG_OUTPUT_DIR=""
  FDK_CONFIG_ANDROID_PACKAGE=""
  FDK_CONFIG_ANDROID_TRACK=""
  FDK_CONFIG_PLAY_JSON_KEY=""
  FDK_CONFIG_IOS_BUNDLE_ID=""
  FDK_CONFIG_ASC_KEY_ID=""
  FDK_CONFIG_ASC_ISSUER_ID=""
  FDK_CONFIG_ASC_KEY_PATH=""
  FDK_CONFIG_ASC_API_KEY_PATH=""
  FDK_CONFIG_FLAVOR=""
  FDK_CONFIG_DART_DEFINE_FROM_FILE=""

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
      APP_DIR)                 FDK_CONFIG_APP_DIR="$value" ;;
      OUTPUT_DIR)              FDK_CONFIG_OUTPUT_DIR="$value" ;;
      ANDROID_PACKAGE)         FDK_CONFIG_ANDROID_PACKAGE="$value" ;;
      ANDROID_TRACK)           FDK_CONFIG_ANDROID_TRACK="$value" ;;
      PLAY_JSON_KEY)           FDK_CONFIG_PLAY_JSON_KEY="$value" ;;
      IOS_BUNDLE_ID)           FDK_CONFIG_IOS_BUNDLE_ID="$value" ;;
      ASC_KEY_ID)              FDK_CONFIG_ASC_KEY_ID="$value" ;;
      ASC_ISSUER_ID)           FDK_CONFIG_ASC_ISSUER_ID="$value" ;;
      ASC_KEY_PATH)            FDK_CONFIG_ASC_KEY_PATH="$value" ;;
      ASC_API_KEY_PATH)        FDK_CONFIG_ASC_API_KEY_PATH="$value" ;;
      FLAVOR)                  FDK_CONFIG_FLAVOR="$value" ;;
      DART_DEFINE_FROM_FILE)   FDK_CONFIG_DART_DEFINE_FROM_FILE="$value" ;;
    esac
  done < "$config_file"

  return 0
}

# Define FDK_APP_DIR a partir do config ou da detecção automática.
# Uso: fdk_detect_app_dir [android|ios]
# Requer fdk_config_load executado antes. Retorna 1 quando não encontra
# um único app válido.
fdk_detect_app_dir() {
  local platform="${1:-android}"
  local label="$platform"

  [[ "$platform" == "android" ]] && label="Android"
  [[ "$platform" == "ios" ]] && label="iOS"

  FDK_APP_DIR=""

  if [[ -n "${FDK_CONFIG_APP_DIR:-}" ]]; then
    if [[ -d "$FDK_CONFIG_APP_DIR" && -f "$FDK_CONFIG_APP_DIR/pubspec.yaml" && -d "$FDK_CONFIG_APP_DIR/$platform" ]]; then
      FDK_APP_DIR="$FDK_CONFIG_APP_DIR"
      fdk_info "APP_DIR definido em .flutter-deploy/config: $FDK_APP_DIR"
      return 0
    fi

    fdk_error "APP_DIR configurado não é um app Flutter válido para $label: $FDK_CONFIG_APP_DIR"
    return 1
  fi

  # Projeto Flutter convencional.
  if [[ -f "pubspec.yaml" && -d "$platform" ]]; then
    FDK_APP_DIR="."
    return 0
  fi

  # Aplicativos em monorepos com estrutura apps/.
  if [[ -d "apps" ]]; then
    local candidates=()
    local dir

    for dir in apps/*; do
      if [[ -d "$dir" && -f "$dir/pubspec.yaml" && -d "$dir/$platform" ]]; then
        candidates+=("$dir")
      fi
    done

    if [[ ${#candidates[@]} -eq 1 ]]; then
      FDK_APP_DIR="${candidates[0]}"
      return 0
    fi

    if [[ ${#candidates[@]} -eq 0 ]]; then
      fdk_error "Nenhum aplicativo Flutter com $label foi localizado."
      fdk_info "Esperado: $platform/ ou apps/<app>/$platform."
      return 1
    fi

    fdk_error "Mais de um aplicativo Flutter foi encontrado."
    fdk_info "Defina APP_DIR em .flutter-deploy/config para escolher um."

    for dir in "${candidates[@]}"; do
      fdk_info "Encontrado: $dir"
    done

    return 1
  fi

  fdk_error "Nenhum aplicativo Flutter com $label foi localizado."
  fdk_info "Esperado: $platform/ ou apps/<app>/$platform."
  return 1
}

# Lê o applicationId do Gradle do app. Imprime o valor; retorna 1 se ausente.
fdk_android_package() {
  local app_dir="${1:-.}"
  local gradle_file
  local package_name

  for gradle_file in "$app_dir/android/app/build.gradle" "$app_dir/android/app/build.gradle.kts"; do
    [[ -f "$gradle_file" ]] || continue

    package_name="$(sed -nE 's/^[[:space:]]*applicationId[[:space:]]*=?[[:space:]]*"([^"]+)".*/\1/p' "$gradle_file" | head -n 1)"

    if [[ -n "$package_name" ]]; then
      printf '%s\n' "$package_name"
      return 0
    fi
  done

  return 1
}

# Lê o PRODUCT_BUNDLE_IDENTIFIER do projeto Xcode. Imprime o valor;
# retorna 1 se ausente. Ignora o bundle dos testes.
fdk_ios_bundle_id() {
  local app_dir="${1:-.}"
  local pbxproj="$app_dir/ios/Runner.xcodeproj/project.pbxproj"

  [[ -f "$pbxproj" ]] || return 1

  sed -nE 's/.*PRODUCT_BUNDLE_IDENTIFIER = "?([^";]+)"?;.*/\1/p' "$pbxproj" \
    | grep -v 'RunnerTests' \
    | grep -v '\$(' \
    | head -n 1
}

# Garante uma entrada no .gitignore do diretório atual.
# Retorna 0 se adicionou, 1 se já existia.
fdk_gitignore_add() {
  local entry="$1"
  local gitignore=".gitignore"

  if [[ -f "$gitignore" ]] && grep -qxF "$entry" "$gitignore"; then
    return 1
  fi

  if [[ -s "$gitignore" ]]; then
    printf '\n%s\n' "$entry" >> "$gitignore"
  else
    printf '%s\n' "$entry" > "$gitignore"
  fi

  return 0
}

# Pede confirmação ao usuário.
# Retorna: 0 = sim, 1 = não, 2 = erro (non-TTY ou leitura falhou).
fdk_confirm() {
  local prompt="$1"
  local assume_yes="${2:-false}"

  if [[ "$assume_yes" == true ]]; then
    return 0
  fi

  if [[ ! -t 0 ]]; then
    fdk_error "Confirmação necessária em modo não interativo."
    fdk_info "Use --yes para publicar sem confirmação."
    return 2
  fi

  local answer

  if ! read -r -p "$prompt [s/N] " answer; then
    fdk_error "Não foi possível ler a confirmação."
    return 2
  fi

  case "$answer" in
    s|S|y|Y|sim|Sim|SIM) return 0 ;;
    *) return 1 ;;
  esac
}
