#!/bin/bash
# sqlite/tools/bench.sh   Times the three stores on one graph of 200,000 nodes and 1,000,000 links, each in a process
# of its own, and prints the times and peak memory. Exits non-zero when the three stores give other answers.
# It works in a temporary workspace like sqlite/tools/check.sh.
root="$(cd "$(dirname "$0")/../.." && pwd)" || exit 1
set -eo pipefail
BLOOD="${BLOOD:-blood}"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bloody-graph"
(cd "$root" && tar --exclude=.git -cf - .) | (cd "$tmp/bloody-graph" && tar -xf -)
rm -f "$tmp/bloody-graph/workspace.blood"
# Test the store against this copy of the library, not against the published commit it names.
sed -i.bak 's#Dep { name: "bloody_graph", source: .Git {[^}]*}, caps: \[.Fs\] },#Dep { name: "bloody_graph", source: .Path { path: ".." } },#' "$tmp/bloody-graph/sqlite/package.blood"
cat > "$tmp/workspace.blood" <<WS
Workspace {
    members: ["bloody-graph", "bloody-graph/sqlite", "bloody-graph/sqlite/bench"]
    toolchain: "0.0.23"
}
WS
cd "$tmp" || exit 1
"$BLOOD" pkg lock > "$tmp/lock.log" 2>&1 || { cat "$tmp/lock.log"; exit 1; }
"$BLOOD" build bloody_graph_sqlite.bench.main -o "$tmp/bench-bin" > "$tmp/build.log" 2>&1 || { cat "$tmp/build.log"; exit 1; }
bin="$tmp/bench-bin"
mkdir "$tmp/data"

# Times one store: writes its file in a process of its own, then measures it in another under /usr/bin/time.
# Prints the file's key=value lines and the peak memory in bytes to $tmp/out.<store>.
measure() {
  store=$1
  path="$tmp/data/graph.$store"
  rm -f "$path" "$path.part"
  if [ "$store" != memory ]; then "$bin" write "$store" "$path" || { echo "bench.sh: writing $store failed" >&2; exit 1; }; fi
  /usr/bin/time -l "$bin" measure "$store" "$path" > "$tmp/out.$store" 2> "$tmp/time.$store" || { cat "$tmp/time.$store" >&2; echo "bench.sh: measuring $store failed" >&2; exit 1; }
  awk '/maximum resident set size/ { print $1 }' "$tmp/time.$store" > "$tmp/peak.$store"
  if [ "$store" = memory ]; then echo 0 > "$tmp/size.$store"; else stat -f %z "$path" > "$tmp/size.$store"; fi
}

for store in memory file sqlite; do measure "$store"; done

value() { grep "^$2=" "$tmp/out.$1" | cut -d= -f2; }
ms() { awk -v ns="$1" 'BEGIN { printf "%.1f", ns / 1000000 }'; }
mb() { awk -v b="$1" 'BEGIN { printf "%.1f", b / 1048576 }'; }

printf '%-8s %10s %10s %12s %10s %10s %10s %10s\n' store open_ms reach_ms path_ms circles_ms peak_MB file_MB circles
for store in memory file sqlite; do
  printf '%-8s %10s %10s %12s %10s %10s %10s %10s\n' "$store" \
    "$(ms "$(value $store open_ns)")" "$(ms "$(value $store reach_ns)")" "$(ms "$(value $store path_ns)")" \
    "$(ms "$(value $store circles_ns)")" "$(mb "$(cat "$tmp/peak.$store")")" "$(mb "$(cat "$tmp/size.$store")")" "$(value $store circles)"
done
echo "answers: reach_count=$(value memory reach_count) path_links=$(value memory path_links) circles=$(value memory circles)"

status=0
for key in reach_count path_links circles; do
  for store in file sqlite; do
    if [ "$(value $store $key)" != "$(value memory $key)" ]; then
      echo "bench.sh: $store gives $key $(value $store $key), the memory store gives $(value memory $key)" >&2
      status=1
    fi
  done
done
[ $status -eq 0 ] && echo "bench.sh: the three stores give the same answers"
exit $status
