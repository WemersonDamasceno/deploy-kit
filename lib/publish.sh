#!/bin/bash

# ==========================================
# Flutter Deploy Kit - Publish
# ==========================================

# Publica o App Bundle no Google Play usando fastlane supply.
fdk_publish_android() {
  fdk_section "Flutter Deploy Kit - Android Publish"

  local caller_dir="$PWD"
  local aab_override=""
  local package_override=""
  local track=""
  local dry_run=false
  local assume_yes=false

  # ==========================================
  # Interpretação dos argumentos
  # ==========================================

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --track)
        track="${2:-}"

        if [[ -z "$track" ]]; then
          fdk_error "--track exige um valor."
          return 1
        fi

        shift 2
        ;;

      --aab)
        aab_override="${2:-}"

        if [[ -z "$aab_override" ]]; then
          fdk_error "--aab exige um caminho."
          return 1
        fi

        shift 2
        ;;

      --package)
        package_override="${2:-}"

        if [[ -z "$package_override" ]]; then
          fdk_error "--package exige um valor."
          return 1
        fi

        shift 2
        ;;

      --dry-run)
        dry_run=true
        shift
        ;;

      --yes|-y)
        assume_yes=true
        shift
        ;;

      *)
        fdk_error "Argumento desconhecido: $1"
        return 1
        ;;
    esac
  done

  # ==========================================
  # Configuração e projeto
  # ==========================================

  fdk_config_load || true

  local dist_root="${FDK_CONFIG_OUTPUT_DIR:-dist}"

  if ! fdk_detect_app_dir; then
    return 1
  fi

  local app_dir="$FDK_APP_DIR"
  local app_name
  app_name="$(fdk_project_name "$app_dir/pubspec.yaml")"

  if [[ -z "$app_name" ]]; then
    fdk_error "Não foi possível identificar o nome do aplicativo."
    return 1
  fi

  # ==========================================
  # Resolve o AAB
  # ==========================================

  local aab_path="$aab_override"

  if [[ -z "$aab_path" ]]; then
    local dist_aab="$caller_dir/$dist_root/$app_name/android/aab/app-release.aab"
    local flutter_aab="$app_dir/build/app/outputs/bundle/release/app-release.aab"

    if [[ -f "$dist_aab" ]]; then
      aab_path="$dist_aab"
    elif [[ -f "$flutter_aab" ]]; then
      aab_path="$flutter_aab"
    else
      fdk_error "App Bundle não encontrado."
      fdk_info "Rode antes: flutter-deploy build android --aab"
      return 1
    fi
  fi

  if [[ ! -f "$aab_path" ]]; then
    fdk_error "App Bundle não encontrado: $aab_path"
    return 1
  fi

  # ==========================================
  # Pacote, track e credencial
  # ==========================================

  local package_name="$package_override"

  if [[ -z "$package_name" ]]; then
    package_name="${FDK_CONFIG_ANDROID_PACKAGE:-}"
  fi

  if [[ -z "$package_name" ]]; then
    package_name="$(fdk_android_package "$app_dir")"
  fi

  if [[ -z "$package_name" ]]; then
    fdk_error "Não foi possível identificar o applicationId."
    fdk_info "Defina ANDROID_PACKAGE em .flutter-deploy/config."
    return 1
  fi

  if [[ -z "$track" ]]; then
    track="${FDK_CONFIG_ANDROID_TRACK:-internal}"
  fi

  case "$track" in
    internal|alpha|beta|production) ;;
    *)
      fdk_error "Track inválido: $track"
      fdk_info "Use: internal, alpha, beta ou production."
      return 1
      ;;
  esac

  local json_key="${PLAY_STORE_JSON_KEY:-${FDK_CONFIG_PLAY_JSON_KEY:-}}"

  if [[ -z "$json_key" ]]; then
    fdk_error "Credencial do Google Play não configurada."
    fdk_info "Defina PLAY_JSON_KEY em .flutter-deploy/config"
    fdk_info "ou a variável de ambiente PLAY_STORE_JSON_KEY."
    return 1
  fi

  # Expande ~ no início do caminho.
  json_key="${json_key/#\~/$HOME}"

  if [[ ! -f "$json_key" ]]; then
    fdk_error "Arquivo de credencial não encontrado: $json_key"
    return 1
  fi

  # ==========================================
  # Resumo
  # ==========================================

  fdk_section "Resumo da Publicação"

  fdk_info "Aplicativo: $app_name"
  fdk_info "Pacote: $package_name"
  fdk_info "AAB: $aab_path"
  fdk_info "Track: $track"
  fdk_info "Credencial: $json_key"

  local publish_cmd=(fastlane supply
    --aab "$aab_path"
    --json_key "$json_key"
    --package_name "$package_name"
    --track "$track")

  if [[ "$dry_run" == true ]]; then
    fdk_info "Modo de simulação ativado."
    fdk_info "Comando previsto: ${publish_cmd[*]}"
    return 0
  fi

  # ==========================================
  # Verificações finais
  # ==========================================

  if ! fdk_command_exists fastlane; then
    fdk_error "fastlane não encontrado."
    fdk_info "Instale com: brew install fastlane (ou gem install fastlane)."
    return 1
  fi

  if [[ "$assume_yes" != true ]]; then
    if [[ ! -t 0 ]]; then
      fdk_error "Confirmação necessária em modo não interativo."
      fdk_info "Use --yes para publicar sem confirmação."
      return 1
    fi

    local answer

    if ! read -r -p "Publicar no track '$track'? [s/N] " answer; then
      fdk_error "Não foi possível ler a confirmação."
      return 1
    fi

    case "$answer" in
      s|S|y|Y|sim|Sim|SIM) ;;
      *)
        fdk_info "Publicação cancelada."
        return 0
        ;;
    esac
  fi

  # ==========================================
  # Publicação
  # ==========================================

  fdk_section "Publicação"

  fdk_info "Enviando App Bundle para o Google Play ($track)..."

  if ! "${publish_cmd[@]}"; then
    fdk_error "Falha ao publicar no Google Play."
    return 1
  fi

  fdk_success "Publicação concluída no track '$track'!"
}
