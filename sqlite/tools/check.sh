#!/bin/bash
# sqlite/tools/check.sh   Checks and tests the SQLite store in a temporary workspace: a copy of this repository
# and of bloody-sqlite (from $BLOODY_SQLITE, else ../bloody-sqlite beside the repository), without their .git folders.
root="$(cd "$(dirname "$0")/../.." && pwd)" || exit 1
set -eo pipefail
BLOOD="${BLOOD:-blood}"
src="${BLOODY_SQLITE:-$root/../bloody-sqlite}"
src="$(cd "$src" && pwd)" || { echo "sqlite/tools/check.sh: no bloody-sqlite at $src" >&2; exit 1; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bloody-graph" "$tmp/bloody-sqlite"
(cd "$root" && tar --exclude=.git -cf - .) | (cd "$tmp/bloody-graph" && tar -xf -)
(cd "$src" && tar --exclude=.git -cf - .) | (cd "$tmp/bloody-sqlite" && tar -xf -)
# Each member is checked as a member of this workspace, not with its own workspace file.
rm -f "$tmp/bloody-graph/workspace.blood" "$tmp/bloody-sqlite/workspace.blood"
cat > "$tmp/workspace.blood" <<WS
Workspace {
    members: ["bloody-graph", "bloody-graph/sqlite", "bloody-sqlite"]
    toolchain: "0.0.23"
}
WS
cd "$tmp" || exit 1
bloody-sqlite/tools/build-libs.sh
run() { if ! "$BLOOD" "$@" > "$tmp/log" 2>&1; then cat "$tmp/log"; exit 1; fi; tail -1 "$tmp/log"; }
run check
run test
echo "sqlite: check and tests pass"
