#!/bin/bash
# Checks that an app is asked the same things with Saguru's agent watching its network as without it:
# server trust, redirects, passwords, cookies. Runs tests/network/fidelity.m in the booted simulator against a
# local HTTPS server, first bare (what iOS does) and then with the agent.
#   scripts/test-network.sh
# Needs build/Saguru.app (scripts/build.sh) and a booted simulator.
set -uo pipefail
cd "$(dirname "$0")/.."
AGENT="$PWD/build/Saguru.app/Contents/Resources/SaguruAgent.dylib"
[[ -f "$AGENT" ]] || { echo "Falta $AGENT: ejecuta scripts/build.sh"; exit 1; }
DEVICE="$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)"
[[ -n "$DEVICE" ]] || { echo "No hay ningún simulador arrancado"; exit 1; }
WORK="$(mktemp -d)"
PORT=$((20000 + RANDOM % 20000))
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -days 2 -subj "/CN=127.0.0.1" >/dev/null 2>&1 || exit 1
python3 tests/network/server.py "$PORT" "$WORK/cert.pem" "$WORK/key.pem" & SERVER=$!
trap 'kill $SERVER 2>/dev/null; rm -rf "$WORK"' EXIT
sleep 1
xcrun -sdk iphonesimulator clang -arch "$(uname -m)" -fobjc-arc -mios-simulator-version-min=17.0 -framework Foundation tests/network/fidelity.m -o "$WORK/fidelity" || exit 1
mkdir -p "$WORK/net"

echo "— sin Saguru"
perl -e 'alarm 240; exec @ARGV' xcrun simctl spawn "$DEVICE" "$WORK/fidelity" "$PORT" 2>&1 | grep -v '^$'
bare=${PIPESTATUS[0]}
echo "— con el agente de Saguru"
SIMCTL_CHILD_DYLD_INSERT_LIBRARIES="$AGENT" SIMCTL_CHILD_SAGURU_NET_FOLDER="$WORK/net" perl -e 'alarm 240; exec @ARGV' xcrun simctl spawn "$DEVICE" "$WORK/fidelity" "$PORT" 2>&1 | grep -v '^$'
watched=${PIPESTATUS[0]}
echo "— peticiones que vio el agente: $(grep -c '"phase":"end"' "$WORK/net/events.jsonl" 2>/dev/null || echo 0)"

# Mocks: the list as Saguru hands it to the agent, the particular answers first.
echo "— mocks"
mkdir -p "$WORK/mocks"
python3 - "$WORK/mocks" <<'PY'
import json, sys
folder = sys.argv[1]
H = "https://api.prueba.invalid"
count = 0
def answer(status, body, where="", text="", fault=""):
    global count
    path = f"{folder}/{count}.body"; count += 1
    open(path, "w").write(body)
    return {"status": status, "headers": {"Content-Type": "text/plain"}, "body": path, "delay": 0, "whenIn": where, "whenContains": text, "fault": fault}
def route(method, url, answers, default=0, mode=""):
    return {"id": f"r{len(mocks)}", "method": method, "url": url, "mode": mode, "responses": answers, "default": default}
mocks = []
# Exact addresses first, as Saguru hands them over.
mocks.append(route("GET", H + "/saldo", [answer(200, "exacto")]))
mocks.append(route("GET", H + "/plan", [answer(200, "plan normal"), answer(200, "plan premium", "query", "tipo=premium")]))
mocks.append(route("POST", H + "/pago", [answer(402, "sin saldo", "body", "999999"), answer(200, "pagado")], default=1))
mocks.append(route("GET", H + "/perfil", [answer(200, "perfil"), answer(200, "perfil admin", "header", "x-rol: admin")]))
mocks.append(route("GET", H + "/caido", [answer(200, "", fault="offline")]))
mocks.append(route("GET", H + "/lento", [answer(200, "", fault="timeout")]))
mocks.append(route("GET", H + "/cortado", [answer(200, "", fault="lost")]))
mocks.append(route("GET", H + "/turnos", [answer(200, "uno"), answer(500, "dos"), answer(200, "tres")], mode="sequence"))
mocks.append(route("GET", H + "/elegida", [answer(200, "primera"), answer(200, "segunda")], default=1))
mocks.append(route("ANY", H + "/sesion", [answer(200, "cualquiera")]))
mocks.append(route("GET", H + "/users/:id", [answer(200, "usuario")]))
mocks.append(route("GET", H + "/catalogo/*", [answer(200, "catalogo")]))
mocks.append(route("GET", "/salud", [answer(200, "vivo")]))
json.dump(mocks, open(f"{folder}/mocks.json", "w"))
PY
xcrun -sdk iphonesimulator clang -arch "$(uname -m)" -fobjc-arc -mios-simulator-version-min=17.0 -framework Foundation tests/network/mocks.m -o "$WORK/mocktest" || exit 1
SIMCTL_CHILD_DYLD_INSERT_LIBRARIES="$AGENT" SIMCTL_CHILD_SAGURU_NET_FOLDER="$WORK/mocks" perl -e 'alarm 240; exec @ARGV' xcrun simctl spawn "$DEVICE" "$WORK/mocktest" 2>&1 | grep -v '^$'
mocked=${PIPESTATUS[0]}
[[ $bare -eq 0 && $watched -eq 0 && $mocked -eq 0 ]]
