#!/bin/bash
# sqlite/tools/check.sh   Checks and tests the SQLite store in a temporary workspace; bloody-sqlite comes from GitHub.
root="$(cd "$(dirname "$0")/../.." && pwd)" || exit 1
set -eo pipefail
BLOOD="${BLOOD:-blood}"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bloody-graph"
(cd "$root" && tar --exclude=.git -cf - .) | (cd "$tmp/bloody-graph" && tar -xf -)
# Each member is checked as a member of this workspace, not with its own workspace file.
rm -f "$tmp/bloody-graph/workspace.blood"
# Test the store against this copy of the library, not against the published commit it names.
sed -i.bak 's#Dep { name: "bloody_graph", source: .Git {[^}]*}, caps: \[.Fs\] },#Dep { name: "bloody_graph", source: .Path { path: ".." } },#' "$tmp/bloody-graph/sqlite/package.blood"
cat > "$tmp/workspace.blood" <<WS
Workspace {
    members: ["bloody-graph", "bloody-graph/sqlite"]
    toolchain: "0.0.23"
}
WS
cd "$tmp" || exit 1
"$BLOOD" pkg lock > "$tmp/lock.log" 2>&1 || { cat "$tmp/lock.log"; exit 1; }
run() { if ! "$BLOOD" "$@" > "$tmp/log" 2>&1; then cat "$tmp/log"; exit 1; fi; tail -1 "$tmp/log"; }
run check
run test
echo "sqlite: check and tests pass"
