#!/bin/bash
# Checks sharing a project (Sources/saguru/Sharing.swift): packing, receiving, the pre-export hook and the
# camera's pictures travelling inside the project. Runs in a throwaway home folder.
#   scripts/test-share.sh
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# The stores and the packing, without the parts that hang off the panel.
python3 - "$WORK" <<'PY'
import sys
source = open('Sources/saguru/Workspace.swift').read()
open(sys.argv[1] + '/Workspace.swift', 'w').write(source[:source.index('/// Always in sight in the panel')])
source = open('Sources/saguru/Sharing.swift').read()
open(sys.argv[1] + '/Sharing.swift', 'w').write(source[:source.index('extension PanelModel {')])
PY
swiftc -O "$WORK/Workspace.swift" "$WORK/Sharing.swift" Sources/saguru/ProjectLint.swift tests/share/main.swift -o "$WORK/test"
mkdir "$WORK/home"
CFFIXED_USER_HOME="$WORK/home" "$WORK/test"
