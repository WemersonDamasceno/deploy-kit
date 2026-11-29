#!/bin/bash

# ==========================================
# Flutter Deploy Kit - Release
# ==========================================

# Lê o campo "version:" do pubspec e imprime no formato nome+build.
fdk_pubspec_version() {
  local pubspec="$1"
  local value

  value="$(sed -nE 's/^version:[[:space:]]*([^[:space:]#]+).*/\1/p' "$pubspec" | head -n 1)"

  value="${value%\"}"
  value="${value#\"}"
  value="${value%\'}"
  value="${value#\'}"

  printf '%s\n' "$value"
}

# Calcula a próxima versão.
# Uso: fdk_next_version <atual> <patch|minor|major> [build_override]
# Imprime no formato nome+build.
fdk_next_version() {
  local current="$1"
  local bump="$2"
  local build_override="${3:-}"

  local name="${current%%+*}"
  local build="0"

  if [[ "$current" == *"+"* ]]; then
    build="${current##*+}"
  fi

  local major minor patch
  IFS=. read -r major minor patch <<< "$name"

  major="${major:-0}"
  minor="${minor:-0}"
  patch="${patch:-0}"

  case "$bump" in
    patch)
      patch=$((patch + 1))
      ;;
    minor)
      minor=$((minor + 1))
      patch=0
      ;;
    major)
      major=$((major + 1))
      minor=0
      patch=0
      ;;
    *)
      return 1
      ;;
  esac

  local next_build

  if [[ -n "$build_override" ]]; then
    next_build="$build_override"
  else
    next_build=$((build + 1))
  fi

  printf '%s.%s.%s+%s\n' "$major" "$minor" "$patch" "$next_build"
}

# Grava o campo "version:" no pubspec, preservando o restante do arquivo.
fdk_pubspec_set_version() {
  local pubspec="$1"
  local new_version="$2"
  local tmp mode

  tmp="$(mktemp "${TMPDIR:-/tmp}/fdk-pubspec.XXXXXX")" || return 1

  if ! sed -E "s/^version:[[:space:]]*[^[:space:]#]+/version: $new_version/" "$pubspec" > "$tmp"; then
    rm -f "$tmp"
    return 1
  fi

  mode="$(stat -f '%Lp' "$pubspec" 2>/dev/null || stat -c '%a' "$pubspec" 2>/dev/null || echo 644)"
  chmod "$mode" "$tmp" 2>/dev/null || true

  mv "$tmp" "$pubspec"
}

fdk_release() {
  local platform="$1"
  shift

  fdk_section "Flutter Deploy Kit - Release ($platform)"

  local bump=""
  local build_override=""
  local track=""
  local dry_run=false
  local assume_yes=false

  # ==========================================
  # Interpretação dos argumentos
  # ==========================================

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --patch|--minor|--major)
        if [[ -n "$bump" ]]; then
          fdk_error "Informe apenas um tipo de versão."
          return 1
        fi

        bump="${1#--}"
        shift
        ;;

      --build)
        build_override="${2:-}"

        if [[ -z "$build_override" ]]; then
          fdk_error "--build exige um número."
          return 1
        fi

        if [[ ! "$build_override" =~ ^[0-9]+$ ]]; then
          fdk_error "--build deve ser numérico: $build_override"
          return 1
        fi

        shift 2
        ;;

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

  # ==========================================
  # Configuração e projeto
  # ==========================================

  fdk_config_load || true

  if ! fdk_detect_app_dir "$platform"; then
    return 1
  fi

  local app_dir="$FDK_APP_DIR"
  local pubspec="$app_dir/pubspec.yaml"

  local current
  current="$(fdk_pubspec_version "$pubspec")"

  if [[ -z "$current" ]]; then
    fdk_error "Campo 'version:' não encontrado em $pubspec."
    return 1
  fi

  # ==========================================
  # Tipo de versão (sempre explícito)
  # ==========================================

  if [[ -z "$bump" ]]; then
    if [[ ! -t 0 ]]; then
      fdk_error "Informe o tipo de versão: --patch, --minor ou --major."
      return 1
    fi

    fdk_section "Tipo de versão"

    echo ""
    echo "  [1] Patch (correção)"
    echo "  [2] Minor (funcionalidade)"
    echo "  [3] Major (mudança que quebra)"
    echo ""

    local choice

    if ! read -r -p "Escolha uma opção: " choice; then
      fdk_error "Não foi possível ler a opção."
      return 1
    fi

    case "$choice" in
      1) bump="patch" ;;
      2) bump="minor" ;;
      3) bump="major" ;;
      *)
        fdk_error "Opção inválida."
        return 1
        ;;
    esac
  fi

  local next
  next="$(fdk_next_version "$current" "$bump" "$build_override")"

  if [[ -z "$next" ]]; then
    fdk_error "Não foi possível calcular a próxima versão."
    return 1
  fi

  # ==========================================
  # Resumo
  # ==========================================

  fdk_section "Versão"

  fdk_info "Atual: $current"
  fdk_info "Nova:  $next"
  fdk_info "Arquivo: $pubspec"

  if [[ "$dry_run" == true ]]; then
    fdk_info "Modo de simulação ativado."
    return 0
  fi

  fdk_confirm "Aplicar $next e publicar?" "$assume_yes"
  case $? in
    0) ;;
    1)
      fdk_info "Release cancelado."
      return 0
      ;;
    *)
      return 1
      ;;
  esac

  # ==========================================
  # Atualiza o pubspec (com backup para rollback)
  # ==========================================

  local backup
  backup="$(mktemp "${TMPDIR:-/tmp}/fdk-pubspec-backup.XXXXXX")" || {
    fdk_error "Não foi possível criar backup do pubspec."
    return 1
  }

  if ! cp "$pubspec" "$backup"; then
    rm -f "$backup"
    fdk_error "Não foi possível fazer backup de $pubspec."
    return 1
  fi

  if ! fdk_pubspec_set_version "$pubspec" "$next"; then
    rm -f "$backup"
    fdk_error "Falha ao atualizar $pubspec."
    return 1
  fi

  fdk_success "Versão atualizada para $next."

  # ==========================================
  # Build (subshell para não vazar o diretório)
  # ==========================================

  local build_ok=false

  case "$platform" in
    android)
      if ( fdk_build_android --aab ); then
        build_ok=true
      fi
      ;;
    ios)
      if ( fdk_build_ios ); then
        build_ok=true
      fi
      ;;
  esac

  if [[ "$build_ok" != true ]]; then
    cp "$backup" "$pubspec"
    rm -f "$backup"
    fdk_error "Build falhou; versão restaurada para $current."
    return 1
  fi

  # ==========================================
  # Publicação
  # ==========================================

  local -a publish_args=(--yes)

  if [[ -n "$track" ]]; then
    publish_args+=(--track "$track")
  fi

  local publish_ok=false

  case "$platform" in
    android)
      if ( fdk_publish_android "${publish_args[@]}" ); then
        publish_ok=true
      fi
      ;;
    ios)
      if ( fdk_publish_ios "${publish_args[@]}" ); then
        publish_ok=true
      fi
      ;;
  esac

  rm -f "$backup"

  if [[ "$publish_ok" != true ]]; then
    fdk_error "Build ok, mas a publicação falhou. Versão mantida em $next."
    return 1
  fi

  # ==========================================
  # Finalização
  # ==========================================

  fdk_section "Release Finalizado"

  fdk_success "Versão $next publicada!"
}
