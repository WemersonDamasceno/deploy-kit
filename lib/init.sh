#!/bin/bash

# ==========================================
# Flutter Deploy Kit - Init
# ==========================================

fdk_init() {
  fdk_section "Flutter Deploy Kit - Init"

  local project_name=""
  local app_dir=""

  if [[ -f "pubspec.yaml" ]]; then
    project_name="$(fdk_project_name pubspec.yaml)"

    if [[ -z "$project_name" ]]; then
      project_name="unknown"
    fi

  elif [[ -d "apps" ]]; then
    local candidates=()
    local dir

    for dir in apps/*; do
      if [[ -d "$dir" && -f "$dir/pubspec.yaml" ]]; then
        if [[ -d "$dir/android" || -d "$dir/ios" ]]; then
          candidates+=("$dir")
        fi
      fi
    done

    if [[ ${#candidates[@]} -eq 0 ]]; then
      fdk_error "Nenhum aplicativo Flutter encontrado em apps/."
      return 1
    fi

    project_name="monorepo"

    # Com um único app, já fixa o APP_DIR; com vários, deixa para o usuário.
    if [[ ${#candidates[@]} -eq 1 ]]; then
      app_dir="${candidates[0]}"
    fi

  else
    fdk_error "Este diretório não contém um pubspec.yaml nem apps/."
    fdk_info "Execute flutter-deploy init dentro de um projeto Flutter."
    return 1
  fi

  local config_dir=".flutter-deploy"
  local config_file="$config_dir/config"

  if [[ -f "$config_file" ]]; then
    fdk_warning "Configuração já existente: $config_file"
    fdk_info "Nenhum arquivo foi sobrescrito."
    return 0
  fi

  mkdir -p "$config_dir" || {
    fdk_error "Não foi possível criar $config_dir"
    return 1
  }

  cat > "$config_file" <<CONFIG
# Flutter Deploy Kit Configuration
# Do not store secrets in this file.

# Diretório do app Flutter (útil em monorepos). Vazio = detectar automaticamente.
APP_DIR="$app_dir"

# Diretório de saída dos artefatos, relativo à raiz do projeto.
OUTPUT_DIR="dist"

# applicationId do Android. Vazio = detectar do build.gradle.
ANDROID_PACKAGE=""

# Track padrão de publicação: internal, alpha, beta ou production.
ANDROID_TRACK="internal"

# Caminho para o JSON da service account do Google Play.
# Alternativa: variável de ambiente PLAY_STORE_JSON_KEY.
PLAY_JSON_KEY=""

# Bundle ID do iOS. Vazio = detectar do projeto Xcode.
IOS_BUNDLE_ID=""

# Flavor do Flutter (ex.: production). Vazio = sem flavor.
# Quando definido, o build usa --flavor <value> e o output muda para
# build/app/outputs/bundle/<flavor>Release/ e build/ios/ipa/<app>-<flavor>.ipa
FLAVOR=""

# Caminho para arquivo de defines do Dart (ex.: dart_define/secrets.json).
# Aplica --dart-define-from-file=<path> no build.
DART_DEFINE_FROM_FILE=""

# App Store Connect API key (TestFlight).
# Use ASC_API_KEY_PATH para um JSON pronto, ou as três chaves abaixo.
ASC_KEY_ID=""
ASC_ISSUER_ID=""
ASC_KEY_PATH=""
ASC_API_KEY_PATH=""
CONFIG

  if [[ $? -ne 0 ]]; then
    fdk_error "Falha ao criar configuração."
    return 1
  fi

  local ignored=false

  fdk_gitignore_add ".flutter-deploy/" && ignored=true
  fdk_gitignore_add "dist/" && ignored=true

  fdk_success "Projeto inicializado!"
  fdk_info "Projeto: $project_name"
  fdk_info "Configuração: $config_file"

  if [[ -n "$app_dir" ]]; then
    fdk_info "APP_DIR: $app_dir"
  fi

  if [[ "$ignored" == true ]]; then
    fdk_info "Entradas adicionadas ao .gitignore."
  fi
}
