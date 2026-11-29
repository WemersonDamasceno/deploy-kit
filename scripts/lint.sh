#!/bin/bash

# ==========================================
# Flutter Deploy Kit - Lint
# ==========================================

set -u

cd "$(dirname "$0")/.." || exit 1

status=0

for file in bin/flutter-deploy lib/*.sh scripts/*.sh; do
  [[ -f "$file" ]] || continue

  if ! bash -n "$file"; then
    echo "sintaxe inválida: $file"
    status=1
  fi
done

if command -v shellcheck >/dev/null 2>&1; then
  if ! shellcheck bin/flutter-deploy lib/*.sh scripts/*.sh; then
    status=1
  fi
else
  echo "shellcheck não instalado; verificação apenas de sintaxe."
fi

if [[ "$status" -eq 0 ]]; then
  echo "lint ok"
fi

exit "$status"
