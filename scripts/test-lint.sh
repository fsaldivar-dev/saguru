#!/bin/bash
# Checks what Saguru flags as sensitive before a project is shared (Sources/saguru/ProjectLint.swift).
#   scripts/test-lint.sh
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
swiftc -O Sources/saguru/ProjectLint.swift tests/lint/main.swift -o "$WORK/test"
"$WORK/test"
