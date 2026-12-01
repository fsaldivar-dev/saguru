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
[[ $bare -eq 0 && $watched -eq 0 ]]
