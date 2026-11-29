#!/bin/bash

# ==========================================
# Flutter Deploy Kit - Build
# ==========================================

# Gera um artefato Android e o copia para o diretório de saída.
# Uso: fdk_build_artifact <apk|aab> <output_dir> <app_name> [flavor] [dart_define_from_file]
fdk_build_artifact() {
  local kind="$1"
  local output_dir="$2"
  local app_name="$3"
  local flavor="${4:-}"
  local dart_define_from_file="${5:-}"

  local label source_file
  local -a build_cmd

  case "$kind" in
    apk)
      label="APK"
      build_cmd=(flutter build apk --release)
      if [[ -n "$flavor" ]]; then
        build_cmd+=(--flavor "$flavor")
        source_file="build/app/outputs/flutter-apk/app-${flavor}-release.apk"
      else
        source_file="build/app/outputs/flutter-apk/app-release.apk"
      fi
      ;;
    aab)
      label="App Bundle"
      build_cmd=(flutter build appbundle --release)
      if [[ -n "$flavor" ]]; then
        build_cmd+=(--flavor "$flavor")
        source_file="build/app/outputs/bundle/${flavor}Release/app-release.aab"
      else
        source_file="build/app/outputs/bundle/release/app-release.aab"
      fi
      ;;
    *)
      fdk_error "Tipo de artefato desconhecido: $kind"
      return 1
      ;;
  esac

  if [[ -n "$dart_define_from_file" ]]; then
    build_cmd+=(--dart-define-from-file="$dart_define_from_file")
  fi

  fdk_section "Build $label"
  fdk_info "Gerando $label release..."

  if ! "${build_cmd[@]}"; then
    fdk_error "Falha ao gerar $label."
    return 1
  fi

  if [[ ! -f "$source_file" ]]; then
    fdk_warning "Build concluído, mas $label não foi localizado."
    fdk_info "Verifique: $source_file"
    return 1
  fi

  fdk_success "$label gerado com sucesso!"

  local output_name
  if [[ -n "$flavor" ]]; then
    case "$kind" in
      apk)  output_name="app-${flavor}-release.apk" ;;
      aab)  output_name="app-release.aab" ;;
    esac
  else
    case "$kind" in
      apk)  output_name="app-release.apk" ;;
      aab)  output_name="app-release.aab" ;;
    esac
  fi

  local output_file="$output_dir/$kind/$output_name"

  if ! mkdir -p "$output_dir/$kind"; then
    fdk_error "Não foi possível criar o diretório de saída de $label."
    return 1
  fi

  if ! cp "$source_file" "$output_file"; then
    fdk_error "Falha ao copiar $label para dist."
    return 1
  fi

  fdk_success "$label copiado para dist!"
  fdk_info "Aplicativo: $app_name"
  fdk_info "Origem: $source_file"
  fdk_info "Destino: $output_file"
  fdk_info "Tamanho: $(du -h "$output_file" | awk '{print $1}')"
  fdk_info "Data: $(date '+%d/%m/%Y %H:%M:%S')"
}

fdk_build_android() {
  fdk_section "Flutter Deploy Kit - Android Build"

  local caller_dir="$PWD"

  # Configuração opcional do projeto (.flutter-deploy/config).
  fdk_config_load || true

  local dist_root="${FDK_CONFIG_OUTPUT_DIR:-dist}"
  local flavor="${FDK_CONFIG_FLAVOR:-}"
  local dart_define_from_file="${FDK_CONFIG_DART_DEFINE_FROM_FILE:-}"

  # ==========================================
  # Detecta o aplicativo Flutter
  # ==========================================

  if ! fdk_detect_app_dir; then
    return 1
  fi

  local app_dir="$FDK_APP_DIR"

  fdk_success "Aplicativo localizado: $app_dir"

  # ==========================================
  # Interpretação dos argumentos
  # ==========================================

  local dry_run=false
  local build_type=""
  local arg
  local format_selected=false

  for arg in "$@"; do
    case "$arg" in
      --dry-run)
        dry_run=true
        ;;

      --apk|--aab|--both)
        if [[ "$format_selected" == true ]]; then
          fdk_error "Informe apenas um tipo de build."
          return 1
        fi

        format_selected=true

        case "$arg" in
          --apk)  build_type="apk" ;;
          --aab)  build_type="aab" ;;
          --both) build_type="both" ;;
        esac
        ;;

      *)
        fdk_error "Argumento desconhecido: $arg"
        return 1
        ;;
    esac
  done

  # ==========================================
  # Menu interativo
  # ==========================================

  if [[ -z "$build_type" ]]; then

    if [[ ! -t 0 ]]; then
      fdk_error "Entrada interativa indisponível."
      fdk_info "Informe o tipo de build: --apk, --aab ou --both."
      return 1
    fi

    fdk_section "Tipo de Build"

    echo ""
    echo "  [1] APK"
    echo "  [2] App Bundle (AAB)"
    echo "  [3] APK + App Bundle"
    echo "  [4] Cancelar"
    echo ""

    local build_choice

    if ! read -r -p "Escolha uma opção: " build_choice; then
      fdk_error "Não foi possível ler a opção."
      return 1
    fi

    case "$build_choice" in
      1)
        build_type="apk"
        ;;
      2)
        build_type="aab"
        ;;
      3)
        build_type="both"
        ;;
      4)
        fdk_info "Build cancelado."
        return 0
        ;;
      *)
        fdk_error "Opção inválida."
        return 1
        ;;
    esac

  fi

  fdk_info "Tipo selecionado: $build_type"

  if [[ -n "$flavor" ]]; then
    fdk_info "Flavor: $flavor"
  fi

  if [[ -n "$dart_define_from_file" ]]; then
    fdk_info "Dart defines: $dart_define_from_file"
  fi

  # ==========================================
  # Modo de simulação
  # ==========================================

  if [[ "$dry_run" == true ]]; then

    fdk_info "Modo de simulação ativado."
    fdk_info "Diretório do aplicativo: $app_dir"
    fdk_info "Comando previsto: flutter pub get"

    local aab_src apk_src

    if [[ -n "$flavor" ]]; then
      apk_src="build/app/outputs/flutter-apk/app-${flavor}-release.apk"
      aab_src="build/app/outputs/bundle/${flavor}Release/app-release.aab"
    else
      apk_src="build/app/outputs/flutter-apk/app-release.apk"
      aab_src="build/app/outputs/bundle/release/app-release.aab"
    fi

    local flavor_suffix=""
    [[ -n "$flavor" ]] && flavor_suffix="-${flavor}"

    case "$build_type" in
      apk)
        fdk_info "Comando previsto: flutter build apk --release${flavor:+ --flavor $flavor}${dart_define_from_file:+ --dart-define-from-file=$dart_define_from_file}"
        fdk_info "Destino previsto: $dist_root/<app>/android/apk/app${flavor_suffix}-release.apk"
        ;;
      aab)
        fdk_info "Comando previsto: flutter build appbundle --release${flavor:+ --flavor $flavor}${dart_define_from_file:+ --dart-define-from-file=$dart_define_from_file}"
        fdk_info "Destino previsto: $dist_root/<app>/android/aab/app-release.aab"
        ;;
      both)
        fdk_info "Comando previsto: flutter build apk --release${flavor:+ --flavor $flavor}${dart_define_from_file:+ --dart-define-from-file=$dart_define_from_file}"
        fdk_info "Comando previsto: flutter build appbundle --release${flavor:+ --flavor $flavor}${dart_define_from_file:+ --dart-define-from-file=$dart_define_from_file}"
        fdk_info "Destino previsto: $dist_root/<app>/android/apk/app${flavor_suffix}-release.apk"
        fdk_info "Destino previsto: $dist_root/<app>/android/aab/app-release.aab"
        ;;
    esac

    return 0
  fi

  # ==========================================
  # Acessa o aplicativo
  # ==========================================

  cd "$app_dir" || {
    fdk_error "Não foi possível acessar o diretório do aplicativo."
    return 1
  }

  # ==========================================
  # Dependências
  # ==========================================

  fdk_section "Dependências"

  fdk_info "Executando flutter pub get..."

  if ! flutter pub get; then
    fdk_error "Falha ao obter dependências."
    return 1
  fi

  fdk_success "Dependências atualizadas."

  # ==========================================
  # Identifica o nome do aplicativo
  # ==========================================

  local app_name
  app_name="$(fdk_project_name pubspec.yaml)"

  if [[ -z "$app_name" ]]; then
    fdk_error "Não foi possível identificar o nome do aplicativo."
    return 1
  fi

  # ==========================================
  # Diretório central de artefatos
  # ==========================================

  local output_dir="$caller_dir/$dist_root/$app_name/android"

  fdk_info "Diretório de saída: $output_dir"

  # ==========================================
  # Build
  # ==========================================

  if [[ "$build_type" == "apk" || "$build_type" == "both" ]]; then
    fdk_build_artifact apk "$output_dir" "$app_name" "$flavor" "$dart_define_from_file" || return 1
  fi

  if [[ "$build_type" == "aab" || "$build_type" == "both" ]]; then
    fdk_build_artifact aab "$output_dir" "$app_name" "$flavor" "$dart_define_from_file" || return 1
  fi

  # ==========================================
  # Finalização
  # ==========================================

  fdk_section "Build Finalizado"

  fdk_success "Processo de build concluído!"
}

fdk_build_ios() {
  fdk_section "Flutter Deploy Kit - iOS Build"

  if [[ "$(uname -s)" != "Darwin" ]]; then
    fdk_error "Build iOS só é possível no macOS."
    return 1
  fi

  local caller_dir="$PWD"

  # Configuração opcional do projeto (.flutter-deploy/config).
  fdk_config_load || true

  local dist_root="${FDK_CONFIG_OUTPUT_DIR:-dist}"
  local flavor="${FDK_CONFIG_FLAVOR:-}"
  local dart_define_from_file="${FDK_CONFIG_DART_DEFINE_FROM_FILE:-}"

  # ==========================================
  # Detecta o aplicativo Flutter
  # ==========================================

  if ! fdk_detect_app_dir ios; then
    return 1
  fi

  local app_dir="$FDK_APP_DIR"

  fdk_success "Aplicativo localizado: $app_dir"

  # ==========================================
  # Interpretação dos argumentos
  # ==========================================

  local dry_run=false
  local arg

  for arg in "$@"; do
    case "$arg" in
      --dry-run)
        dry_run=true
        ;;
      *)
        fdk_error "Argumento desconhecido: $arg"
        return 1
        ;;
    esac
  done

  # ==========================================
  # Modo de simulação
  # ==========================================

  if [[ "$dry_run" == true ]]; then
    fdk_info "Modo de simulação ativado."
    fdk_info "Diretório do aplicativo: $app_dir"
    fdk_info "Comando previsto: flutter pub get"
    
    local flavor_flag=""
    [[ -n "$flavor" ]] && flavor_flag=" --flavor $flavor"
    local dart_define_flag=""
    [[ -n "$dart_define_from_file" ]] && dart_define_flag=" --dart-define-from-file=$dart_define_from_file"
    
    fdk_info "Comando previsto: flutter build ipa --release${flavor_flag}${dart_define_flag}"
    
    local ipa_name
    if [[ -n "$flavor" ]]; then
      local app_name
      app_name="$(fdk_project_name "$app_dir/pubspec.yaml")"
      ipa_name="${app_name}-${flavor}.ipa"
    else
      ipa_name="Runner.ipa"
    fi
    fdk_info "Destino previsto: $dist_root/<app>/ios/ipa/$ipa_name"
    return 0
  fi

  # ==========================================
  # Acessa o aplicativo
  # ==========================================

  cd "$app_dir" || {
    fdk_error "Não foi possível acessar o diretório do aplicativo."
    return 1
  }

  # ==========================================
  # Dependências
  # ==========================================

  fdk_section "Dependências"

  fdk_info "Executando flutter pub get..."

  if ! flutter pub get; then
    fdk_error "Falha ao obter dependências."
    return 1
  fi

  fdk_success "Dependências atualizadas."

  # ==========================================
  # Identifica o nome do aplicativo
  # ==========================================

  local app_name
  app_name="$(fdk_project_name pubspec.yaml)"

  if [[ -z "$app_name" ]]; then
    fdk_error "Não foi possível identificar o nome do aplicativo."
    return 1
  fi

  # ==========================================
  # Build IPA
  # ==========================================

  fdk_section "Build IPA"

  local -a build_cmd=(flutter build ipa --release)

  if [[ -n "$flavor" ]]; then
    build_cmd+=(--flavor "$flavor")
  fi

  if [[ -n "$dart_define_from_file" ]]; then
    build_cmd+=(--dart-define-from-file="$dart_define_from_file")
  fi

  fdk_info "Gerando IPA release..."

  if ! "${build_cmd[@]}"; then
    fdk_error "Falha ao gerar IPA."
    return 1
  fi

  # ==========================================
  # Localiza e copia o IPA
  # ==========================================

  local ipa_source=""
  local candidate

  # Com flavor, o IPA fica em build/ios/ipa/<app>-<flavor>.ipa
  # Sem flavor, fica em build/ios/ipa/Runner.ipa
  if [[ -n "$flavor" ]]; then
    local expected_ipa="build/ios/ipa/${app_name}-${flavor}.ipa"
    [[ -f "$expected_ipa" ]] && ipa_source="$expected_ipa"
  fi

  if [[ -z "$ipa_source" ]]; then
    for candidate in build/ios/ipa/*.ipa; do
      [[ -f "$candidate" ]] && ipa_source="$candidate"
    done
  fi

  if [[ -z "$ipa_source" ]]; then
    fdk_warning "Build concluído, mas o IPA não foi localizado."
    fdk_info "Verifique: build/ios/ipa/"
    return 1
  fi

  fdk_success "IPA gerado com sucesso!"

  local output_dir="$caller_dir/$dist_root/$app_name/ios/ipa"
  local output_file="$output_dir/$(basename "$ipa_source")"

  if ! mkdir -p "$output_dir"; then
    fdk_error "Não foi possível criar o diretório de saída do IPA."
    return 1
  fi

  if ! cp "$ipa_source" "$output_file"; then
    fdk_error "Falha ao copiar IPA para dist."
    return 1
  fi

  fdk_success "IPA copiado para dist!"
  fdk_info "Aplicativo: $app_name"
  fdk_info "Origem: $ipa_source"
  fdk_info "Destino: $output_file"
  fdk_info "Tamanho: $(du -h "$output_file" | awk '{print $1}')"
  fdk_info "Data: $(date '+%d/%m/%Y %H:%M:%S')"
}

# Build both Android (AAB) and iOS (IPA) in one command.
# Uso: fdk_build_all [--dry-run]
fdk_build_all() {
  fdk_section "Flutter Deploy Kit - Build All (Android + iOS)"

  local dry_run=false
  local arg

  for arg in "$@"; do
    case "$arg" in
      --dry-run)
        dry_run=true
        ;;
      *)
        fdk_error "Argumento desconhecido: $arg"
        return 1
        ;;
    esac
  done

  # Build Android AAB
  fdk_info "Iniciando build Android (AAB)..."
  if ! fdk_build_android --aab ${dry_run:+--dry-run}; then
    fdk_error "Build Android falhou."
    return 1
  fi

  # Build iOS IPA (only on macOS)
  if [[ "$(uname -s)" == "Darwin" ]]; then
    fdk_info "Iniciando build iOS (IPA)..."
    if ! fdk_build_ios ${dry_run:+--dry-run}; then
      fdk_error "Build iOS falhou."
      return 1
    fi
  else
    fdk_warning "Build iOS ignorado (requer macOS)."
  fi

  fdk_section "Build All Finalizado"
  fdk_success "Todos os builds concluídos!"
}
