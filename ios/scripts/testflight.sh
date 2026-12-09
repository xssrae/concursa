#!/usr/bin/env bash
# Arquiva o app e envia ao TestFlight. Requer macOS, Xcode 16, XcodeGen e conta paga da Apple.
#
# Variáveis necessárias (chave criada em App Store Connect > Usuários e acesso > Integrações):
#   TEAM_ID        Team ID da conta Apple Developer
#   ASC_KEY_ID     ID da chave da API do App Store Connect
#   ASC_ISSUER_ID  Issuer ID
#   ASC_KEY_PATH   caminho do arquivo AuthKey_XXXX.p8 (fora do repositório)
set -euo pipefail
cd "$(dirname "$0")/.."

: "${TEAM_ID:?defina TEAM_ID}"
: "${ASC_KEY_ID:?defina ASC_KEY_ID}"
: "${ASC_ISSUER_ID:?defina ASC_ISSUER_ID}"
: "${ASC_KEY_PATH:?defina ASC_KEY_PATH}"
[ -f "$ASC_KEY_PATH" ] || { echo "Chave não encontrada: $ASC_KEY_PATH" >&2; exit 1; }
ASC_KEY_PATH="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd)/$(basename "$ASC_KEY_PATH")"

NUMERO_DO_BUILD="${NUMERO_DO_BUILD:-$(date -u +%Y%m%d%H%M)}"
AUTENTICACAO=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$ASC_KEY_PATH"
  -authenticationKeyID "$ASC_KEY_ID"
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"
)

xcodegen generate
rm -rf build/EditaisTI.xcarchive build/exportacao
mkdir -p build

xcodebuild archive \
  -project EditaisTI.xcodeproj \
  -scheme EditaisTI \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/EditaisTI.xcarchive \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CURRENT_PROJECT_VERSION="$NUMERO_DO_BUILD" \
  "${AUTENTICACAO[@]}"

cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>${TEAM_ID}</string>
  <key>signingStyle</key><string>automatic</string>
</dict>
</plist>
PLIST

xcodebuild -exportArchive \
  -archivePath build/EditaisTI.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/exportacao \
  "${AUTENTICACAO[@]}"

echo "Build $NUMERO_DO_BUILD enviado. Acompanhe o processamento no App Store Connect."
