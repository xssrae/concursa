#!/usr/bin/env bash
# Compila e instala o app em um iPhone ou iPad ligado por cabo. Basta um Apple ID gratuito,
# adicionado em Xcode > Settings > Accounts; nesse caso o app expira em 7 dias.
#
# Variáveis opcionais:
#   TEAM_ID      Team ID, se o Xcode tiver mais de um
#   APARELHO_ID  UDID, se houver mais de um aparelho ligado
#   DEMO=1       abre o app com dados fictícios, sem chave de API
set -euo pipefail
cd "$(dirname "$0")/.."

falhar() { echo "$*" >&2; exit 1; }

command -v xcodegen >/dev/null || falhar "Instale o XcodeGen: brew install xcodegen"
mkdir -p build

# ---------- aparelho ----------
xcrun devicectl list devices --json-output build/aparelhos.json >/dev/null
APARELHOS="$(python3 -I - build/aparelhos.json <<'PY'
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    h = d.get("hardwareProperties", {})
    conexao = d.get("connectionProperties", {})
    if (h.get("reality") == "physical" and h.get("platform") == "iOS"
            and conexao.get("tunnelState") != "unavailable"):
        modo = d.get("deviceProperties", {}).get("developerModeStatus", "?")
        print(h["udid"], modo, h.get("marketingName", ""))
PY
)"
if [ -n "${APARELHO_ID:-}" ]; then
  APARELHOS="$(grep -F "$APARELHO_ID " <<<"$APARELHOS" || true)"
fi
[ -n "$APARELHOS" ] || falhar "Nenhum iPhone ou iPad encontrado. Ligue o cabo, desbloqueie o aparelho e toque em Confiar."
[ "$(wc -l <<<"$APARELHOS")" -eq 1 ] || falhar "Mais de um aparelho. Defina APARELHO_ID:
$APARELHOS"
read -r UDID MODO NOME <<<"$APARELHOS"
[ "$MODO" != "disabled" ] || falhar "Ative o Modo de Desenvolvedor no aparelho ($NOME):
Ajustes > Privacidade e Segurança > Modo de Desenvolvedor. Ele reinicia; depois rode de novo."

# ---------- conta ----------
if [ -z "${TEAM_ID:-}" ]; then
  TEAM_ID="$( (defaults export com.apple.dt.Xcode - 2>/dev/null || true) | python3 -I -c '
import plistlib, sys
try:
    dados = plistlib.loads(sys.stdin.buffer.read())
except Exception:
    sys.exit()
times = set()
for chave in ("IDEProvisioningTeamByIdentifier", "IDEProvisioningTeams"):
    for lista in dados.get(chave, {}).values():
        times.update(t["teamID"] for t in lista if "teamID" in t)
print("\n".join(sorted(times)))
')"
fi
[ -n "$TEAM_ID" ] || falhar "Nenhuma conta no Xcode. Abra Xcode > Settings > Accounts, adicione seu Apple ID e rode de novo."
[ "$(wc -l <<<"$TEAM_ID")" -eq 1 ] || falhar "Há mais de um time. Defina TEAM_ID com um destes:
$TEAM_ID"

# ---------- compilar e instalar ----------
AJUSTES=(DEVELOPMENT_TEAM="$TEAM_ID")
xcodegen generate
xcodebuild build \
  -project Concursa.xcodeproj \
  -scheme Concursa \
  -configuration Debug \
  -destination "platform=iOS,id=$UDID" \
  -derivedDataPath build/aparelho \
  -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration \
  "${AJUSTES[@]}"

xcrun devicectl device install app --device "$UDID" build/aparelho/Build/Products/Debug-iphoneos/Concursa.app

BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw build/aparelho/Build/Products/Debug-iphoneos/Concursa.app/Info.plist)"
ARGUMENTOS=()
[ "${DEMO:-0}" != "1" ] || ARGUMENTOS=(-- -uiTesting)
xcrun devicectl device process launch --device "$UDID" "$BUNDLE_ID" ${ARGUMENTOS[@]+"${ARGUMENTOS[@]}"} \
  || echo "Instalado, mas não abriu. Em Ajustes > Geral > VPN e Gerenciamento de Dispositivo, confie no seu Apple ID e toque no ícone do app."
