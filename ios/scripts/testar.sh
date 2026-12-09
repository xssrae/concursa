#!/usr/bin/env bash
# Gera o projeto e roda os testes em um simulador de iPad. Requer macOS, Xcode 16 e XcodeGen.
set -euo pipefail
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || { echo "Instale o XcodeGen: brew install xcodegen" >&2; exit 1; }
xcodegen generate

# Usa o primeiro iPad disponível, ou o que for passado em SIMULADOR_ID.
SIMULADOR_ID="${SIMULADOR_ID:-$(xcrun simctl list devices available \
  | awk '/^ *iPad/ && !achou { print; achou = 1 }' \
  | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' || true)}"
[ -n "$SIMULADOR_ID" ] || { echo "Nenhum simulador de iPad disponível." >&2; exit 1; }

rm -rf build/Testes.xcresult
xcodebuild test \
  -project EditaisTI.xcodeproj \
  -scheme EditaisTI \
  -destination "platform=iOS Simulator,id=$SIMULADOR_ID" \
  -resultBundlePath build/Testes.xcresult
