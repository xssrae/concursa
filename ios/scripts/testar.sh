#!/usr/bin/env bash
# Gera o projeto e roda os testes em um simulador de iPad ou iPhone. Requer macOS, Xcode 16 e XcodeGen.
set -euo pipefail
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || { echo "Instale o XcodeGen: brew install xcodegen" >&2; exit 1; }
xcodegen generate

# Usa o primeiro aparelho do tipo DISPOSITIVO (iPad ou iPhone), ou o passado em SIMULADOR_ID.
DISPOSITIVO="${DISPOSITIVO:-iPad}"
SIMULADOR_ID="${SIMULADOR_ID:-$(xcrun simctl list devices available \
  | awk -v tipo="$DISPOSITIVO" '$1 == tipo && !achou { print; achou = 1 }' \
  | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' || true)}"
[ -n "$SIMULADOR_ID" ] || { echo "Nenhum simulador de $DISPOSITIVO disponível." >&2; exit 1; }

RESULTADO="build/Testes-$DISPOSITIVO.xcresult"
rm -rf "$RESULTADO"
xcodebuild test \
  -project Concursa.xcodeproj \
  -scheme Concursa \
  -destination "platform=iOS Simulator,id=$SIMULADOR_ID" \
  -resultBundlePath "$RESULTADO"
