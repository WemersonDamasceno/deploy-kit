#!/bin/bash

# ==========================================
# Flutter Deploy Kit - Doctor
# ==========================================

fdk_doctor() {
  local checks_passed=0
  local checks_failed=0
  local checks_warning=0

  fdk_section "Flutter Deploy Kit - Doctor"

  fdk_section "Ferramentas"

  fdk_check_command flutter true
  fdk_check_command dart true
  fdk_check_command git true
  fdk_check_command ruby false
  fdk_check_command fastlane false
  fdk_check_command keytool false
  fdk_check_command adb false

  fdk_section "Apple Toolchain"

  if [[ "$(uname -s)" != "Darwin" ]]; then
    fdk_info "Xcode não se aplica a esta plataforma ($(uname -s))."
  elif fdk_command_exists xcodebuild; then
    fdk_success "$(xcodebuild -version | head -n 1)"
    checks_passed=$((checks_passed + 1))
  else
    fdk_error "Xcode não encontrado"
    checks_failed=$((checks_failed + 1))
  fi

  fdk_section "Android Toolchain"

  local android_sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"

  if [[ -n "$android_sdk" && -d "$android_sdk" ]]; then
    fdk_success "Android SDK: $android_sdk"
    checks_passed=$((checks_passed + 1))
  elif [[ -d "$HOME/Library/Android/sdk" ]]; then
    android_sdk="$HOME/Library/Android/sdk"
    fdk_success "Android SDK: $android_sdk"
    checks_passed=$((checks_passed + 1))
  else
    fdk_error "Android SDK não localizado"
    checks_failed=$((checks_failed + 1))
  fi

  fdk_section "Projeto Flutter"

  if [[ -f "pubspec.yaml" ]]; then
    fdk_success "pubspec.yaml encontrado"
    checks_passed=$((checks_passed + 1))

    if [[ -d "android" ]]; then
      fdk_success "Diretório Android encontrado"
      checks_passed=$((checks_passed + 1))
    else
      fdk_warning "Diretório Android não encontrado"
      checks_warning=$((checks_warning + 1))
    fi

    if [[ -d "ios" ]]; then
      fdk_success "Diretório iOS encontrado"
      checks_passed=$((checks_passed + 1))
    else
      fdk_warning "Diretório iOS não encontrado"
      checks_warning=$((checks_warning + 1))
    fi
  else
    fdk_info "Você não está dentro de um projeto Flutter."
  fi

  fdk_section "Resumo"

  printf "${FDK_GREEN}Verificações positivas: %s${FDK_RESET}\n" "$checks_passed"
  printf "${FDK_YELLOW}Avisos: %s${FDK_RESET}\n" "$checks_warning"
  printf "${FDK_RED}Falhas: %s${FDK_RESET}\n" "$checks_failed"

  if [[ "$checks_failed" -gt 0 ]]; then
    fdk_error "Diagnóstico concluído com falhas."
    return 1
  fi

  fdk_success "Diagnóstico concluído."
  return 0
}
