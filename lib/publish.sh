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
  local flavor="${FDK_CONFIG_FLAVOR:-}"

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
    local flutter_aab

    if [[ -n "$flavor" ]]; then
      flutter_aab="$app_dir/build/app/outputs/bundle/${flavor}Release/app-release.aab"
    else
      flutter_aab="$app_dir/build/app/outputs/bundle/release/app-release.aab"
    fi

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

  if [[ -n "$flavor" ]]; then
    fdk_info "Flavor: $flavor"
  fi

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

  if ! fdk_ensure_fastlane; then
    return 1
  fi

  fdk_confirm "Publicar no track '$track'?" "$assume_yes"
  case $? in
    0) ;;
    1)
      fdk_info "Publicação cancelada."
      return 0
      ;;
    *)
      return 1
      ;;
  esac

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

# Monta o JSON de api_key da App Store Connect a partir de um .p8.
# Uso: fdk_write_asc_api_key_json <key_id> <issuer_id> <p8_path> <out_path>
fdk_write_asc_api_key_json() {
  local key_id="$1"
  local issuer_id="$2"
  local p8_path="$3"
  local out_path="$4"
  local key_content

  key_content="$(awk '{printf "%s\\n", $0}' "$p8_path")"

  (
    umask 077
    cat > "$out_path" <<JSON
{
  "key_id": "$key_id",
  "issuer_id": "$issuer_id",
  "key": "$key_content",
  "in_house": false
}
JSON
  )
}

# Publica o IPA no TestFlight usando fastlane pilot.
fdk_publish_ios() {
  fdk_section "Flutter Deploy Kit - iOS Publish"

  if [[ "$(uname -s)" != "Darwin" ]]; then
    fdk_error "Publicação iOS só é possível no macOS."
    return 1
  fi

  local caller_dir="$PWD"
  local ipa_override=""
  local bundle_override=""
  local dry_run=false
  local assume_yes=false

  # ==========================================
  # Interpretação dos argumentos
  # ==========================================

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --ipa)
        ipa_override="${2:-}"

        if [[ -z "$ipa_override" ]]; then
          fdk_error "--ipa exige um caminho."
          return 1
        fi

        shift 2
        ;;

      --bundle-id)
        bundle_override="${2:-}"

        if [[ -z "$bundle_override" ]]; then
          fdk_error "--bundle-id exige um valor."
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
  local flavor="${FDK_CONFIG_FLAVOR:-}"

  if ! fdk_detect_app_dir ios; then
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
  # Resolve o IPA
  # ==========================================

  local ipa_path="$ipa_override"

  if [[ -z "$ipa_path" ]]; then
    local dist_ipa_dir="$caller_dir/$dist_root/$app_name/ios/ipa"
    local flutter_ipa_dir="$app_dir/build/ios/ipa"
    local candidate

    # Com flavor, o IPA no dist tem nome <app>-<flavor>.ipa
    # No build do Flutter, também fica em build/ios/ipa/<app>-<flavor>.ipa
    # Prefere o artefato do dist; usa o do Flutter como fallback.

    # Primeiro procura no dist
    if [[ -n "$flavor" ]]; then
      local flavored_ipa="$dist_ipa_dir/${app_name}-${flavor}.ipa"
      [[ -f "$flavored_ipa" ]] && ipa_path="$flavored_ipa"
    fi

    if [[ -z "$ipa_path" ]]; then
      for candidate in "$dist_ipa_dir"/*.ipa; do
        if [[ -f "$candidate" ]]; then
          ipa_path="$candidate"
          break
        fi
      done
    fi

    # Fallback para o build do Flutter
    if [[ -z "$ipa_path" ]]; then
      if [[ -n "$flavor" ]]; then
        local flavored_flutter_ipa="$flutter_ipa_dir/${app_name}-${flavor}.ipa"
        [[ -f "$flavored_flutter_ipa" ]] && ipa_path="$flavored_flutter_ipa"
      fi
    fi

    if [[ -z "$ipa_path" ]]; then
      for candidate in "$flutter_ipa_dir"/*.ipa; do
        if [[ -f "$candidate" ]]; then
          ipa_path="$candidate"
          break
        fi
      done
    fi

    if [[ -z "$ipa_path" ]]; then
      fdk_error "IPA não encontrado."
      fdk_info "Rode antes: flutter-deploy build ios"
      return 1
    fi
  fi

  if [[ ! -f "$ipa_path" ]]; then
    fdk_error "IPA não encontrado: $ipa_path"
    return 1
  fi

  # ==========================================
  # Bundle ID
  # ==========================================

  local bundle_id="$bundle_override"

  if [[ -z "$bundle_id" ]]; then
    bundle_id="${FDK_CONFIG_IOS_BUNDLE_ID:-}"
  fi

  if [[ -z "$bundle_id" ]]; then
    bundle_id="$(fdk_ios_bundle_id "$app_dir")"
  fi

  if [[ -z "$bundle_id" ]]; then
    fdk_error "Não foi possível identificar o bundle id do iOS."
    fdk_info "Defina IOS_BUNDLE_ID em .flutter-deploy/config."
    return 1
  fi

  # ==========================================
  # Credencial da App Store Connect
  # ==========================================

  local api_key_path="${APP_STORE_CONNECT_API_KEY_PATH:-${FDK_CONFIG_ASC_API_KEY_PATH:-}}"
  local key_id="${APP_STORE_CONNECT_KEY_ID:-${FDK_CONFIG_ASC_KEY_ID:-}}"
  local issuer_id="${APP_STORE_CONNECT_ISSUER_ID:-${FDK_CONFIG_ASC_ISSUER_ID:-}}"
  local key_path="${APP_STORE_CONNECT_KEY_PATH:-${FDK_CONFIG_ASC_KEY_PATH:-}}"

  api_key_path="${api_key_path/#\~/$HOME}"
  key_path="${key_path/#\~/$HOME}"

  if [[ -n "$api_key_path" ]]; then
    if [[ ! -f "$api_key_path" ]]; then
      fdk_error "Arquivo de credencial não encontrado: $api_key_path"
      return 1
    fi
  else
    if [[ -z "$key_id" || -z "$issuer_id" || -z "$key_path" ]]; then
      fdk_error "Credencial da App Store Connect não configurada."
      fdk_info "Defina ASC_KEY_ID, ASC_ISSUER_ID e ASC_KEY_PATH (.p8)"
      fdk_info "ou ASC_API_KEY_PATH (JSON pronto)."
      return 1
    fi

    if [[ ! -f "$key_path" ]]; then
      fdk_error "Chave .p8 não encontrada: $key_path"
      return 1
    fi
  fi

  # ==========================================
  # Resumo
  # ==========================================

  fdk_section "Resumo da Publicação"

  fdk_info "Aplicativo: $app_name"
  fdk_info "Bundle ID: $bundle_id"
  fdk_info "IPA: $ipa_path"
  fdk_info "Destino: TestFlight"

  if [[ -n "$flavor" ]]; then
    fdk_info "Flavor: $flavor"
  fi

  if [[ -n "$api_key_path" ]]; then
    fdk_info "Credencial: $api_key_path"
  else
    fdk_info "Credencial: $key_path (key_id: $key_id)"
  fi

  if [[ "$dry_run" == true ]]; then
    fdk_info "Modo de simulação ativado."
    fdk_info "Comando previsto: fastlane pilot upload --ipa $ipa_path --app_identifier $bundle_id --api_key_path <json>"
    return 0
  fi

  # ==========================================
  # Verificações finais
  # ==========================================

  if ! fdk_ensure_fastlane; then
    return 1
  fi

  fdk_confirm "Publicar no TestFlight?" "$assume_yes"
  case $? in
    0) ;;
    1)
      fdk_info "Publicação cancelada."
      return 0
      ;;
    *)
      return 1
      ;;
  esac

  # ==========================================
  # Publicação
  # ==========================================

  local cleanup_key=false

  if [[ -z "$api_key_path" ]]; then
    api_key_path="$(mktemp "${TMPDIR:-/tmp}/fdk-asc.XXXXXX")" || {
      fdk_error "Não foi possível criar arquivo temporário."
      return 1
    }

    cleanup_key=true

    if ! fdk_write_asc_api_key_json "$key_id" "$issuer_id" "$key_path" "$api_key_path"; then
      rm -f "$api_key_path"
      fdk_error "Não foi possível montar a credencial da App Store Connect."
      return 1
    fi
  fi

  fdk_section "Publicação"

  fdk_info "Enviando IPA para o TestFlight..."

  if ! fastlane pilot upload \
      --ipa "$ipa_path" \
      --app_identifier "$bundle_id" \
      --api_key_path "$api_key_path"; then
    [[ "$cleanup_key" == true ]] && rm -f "$api_key_path"
    fdk_error "Falha ao publicar no TestFlight."
    return 1
  fi

  if [[ "$cleanup_key" == true ]]; then
    rm -f "$api_key_path"
  fi

  fdk_success "Publicação concluída no TestFlight!"
}

# Deploy both platforms: build + publish Android and iOS.
# Uso: fdk_deploy_all [--track <track>] [--dry-run] [--yes]
fdk_deploy_all() {
  fdk_section "Flutter Deploy Kit - Deploy All (Android + iOS)"

  local track=""
  local dry_run=false
  local assume_yes=false
  local arg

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

  local -a build_args=()
  local -a publish_args=()

  [[ "$dry_run" == true ]] && build_args+=(--dry-run)
  [[ "$dry_run" == true ]] && publish_args+=(--dry-run)
  [[ "$assume_yes" == true ]] && publish_args+=(--yes)
  [[ -n "$track" ]] && publish_args+=(--track "$track")

  # Android: build AAB + publish
  fdk_info "=== Android ==="
  if ! fdk_build_android --aab "${build_args[@]}"; then
    fdk_error "Build Android falhou."
    return 1
  fi

  if ! fdk_publish_android "${publish_args[@]}"; then
    fdk_error "Publish Android falhou."
    return 1
  fi

  # iOS: build IPA + publish (only on macOS)
  if [[ "$(uname -s)" == "Darwin" ]]; then
    fdk_info "=== iOS ==="
    if ! fdk_build_ios "${build_args[@]}"; then
      fdk_error "Build iOS falhou."
      return 1
    fi

    if ! fdk_publish_ios "${publish_args[@]}"; then
      fdk_error "Publish iOS falhou."
      return 1
    fi
  else
    fdk_warning "iOS ignorado (requer macOS)."
  fi

  fdk_section "Deploy All Finalizado"
  fdk_success "Deploy concluído para ambas as plataformas!"
}
