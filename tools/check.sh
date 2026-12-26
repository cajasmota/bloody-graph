#!/bin/bash
# tools/check.sh   Check and test the library, then build the example and compare its output with example/expected.txt.
cd "$(dirname "$0")/.." || exit 1; set -eo pipefail
BLOOD="${BLOOD:-blood}"
python3 tools/limits.py
$BLOOD check 2>&1 | tail -1
$BLOOD test 2>&1 | tail -1
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
$BLOOD build bloody.graph.example.main -o "$tmp/example-bin" 2>&1 | tail -1
"$tmp/example-bin" | diff example/expected.txt -
echo "example: output matches example/expected.txt"
