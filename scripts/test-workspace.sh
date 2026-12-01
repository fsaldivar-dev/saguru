#!/bin/bash
# Checks what an ambiente keeps and what a review forgets (Sources/saguru/Workspace.swift), in a throwaway
# home folder so nothing of yours is touched.
#   scripts/test-workspace.sh
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# Only the store itself, without the views that hang off the panel.
python3 - "$WORK/Workspace.swift" <<'PY'
import sys
source = open('Sources/saguru/Workspace.swift').read()
open(sys.argv[1], 'w').write(source[:source.index('/// Always in sight in the panel')])
PY
swiftc -O "$WORK/Workspace.swift" tests/workspace/main.swift -o "$WORK/test"
mkdir "$WORK/home"
CFFIXED_USER_HOME="$WORK/home" "$WORK/test"
