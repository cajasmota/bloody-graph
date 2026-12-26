# bloody-graph

A Blood library that walks over a graph that somebody else stores. It reads links and never writes them. Your program keeps the graph, in memory or in files, and this library answers the questions: what can be reached, what is the shortest path, which nodes form circles.

Blood 0.0.23. No C code.

## Take it from GitHub

```text
blood pkg add https://github.com/cajasmota/bloody-graph.git --name=bloody_graph --rev=COMMIT --caps Fs
```

## What it can do

- **`reach`**: every node within `n` links of some starting nodes, following links forwards (`Dir.Out`) or backwards (`Dir.In`), with one link kind or every kind (`ANY_KIND`). Each node comes once, with the fewest links it takes to reach it.
- **`shortest_path`**: the nodes of a shortest path between two nodes, both ends included, or nothing when there is no path.
- **`circles`**: the groups of nodes that reach each other (strongly connected parts). A single node is a circle only when it links to itself.
- **`pagerank`**: one rank per node, summing to 1, over the links of one kind or every kind: `let ranks = pagerank(ANY_KIND)?`.
- **`Memory`**: a graph held in memory, with attributes such as `name` for each node, built from a list of links.

## What it cannot do

- It only reads. There is no adding or removing of links or nodes through this library.
- No centrality other than PageRank, and no link weights. A link has a kind, a number from 0 to 65534; that is a label, not a weight.
- Node numbers must be `0` to `node_count() - 1`. A store with ids of its own keeps the mapping itself.
- A walk takes one kind of link, or every kind. It cannot mix two chosen kinds in one call.
- Attributes come from the store's `attr`. `Memory` is the library's only store; it sets them with `set_attr`.

## Example

The example builds a small graph of who calls whom, prints who reaches `lex` in 2 steps backwards, a shortest path and the circles. Run it from an empty folder:

```sh
git clone https://github.com/cajasmota/bloody-graph
```

Create `workspace.blood`:

```blood
Workspace {
    members: [".", "bloody-graph"]
    toolchain: "0.0.23"
}
```

Create `package.blood`:

```blood
Package {
    name: "bloody_graph_example"
    entry: "bloody_graph.example.main"
    deps: [Dep { name: "bloody_graph", source: .Path { path: "bloody-graph" } }]
}
```

Create `main.blood`:

```blood
namespace bloody_graph.example

/// The calls of a small program as (caller, callee, kind). Kind 0 is a call.
priv fn calls() -> Vec<(u32, u32, u16)> {
    let v: Vec<(u32, u32, u16)> = []
    v.push((0, 1, 0))
    v.push((0, 3, 0))
    v.push((0, 5, 0))
    v.push((1, 2, 0))
    v.push((3, 1, 0))
    v.push((3, 4, 0))
    v.push((5, 6, 0))
    v.push((6, 2, 0))
    v.push((7, 8, 0))
    v.push((8, 7, 0))
    v.push((9, 9, 0))
    v
}

/// The names of the functions; node i is the function `names()[i]`.
priv fn names() -> Vec<str> {
    let v: Vec<str> = []
    v.push("main")
    v.push("parse")
    v.push("lex")
    v.push("load")
    v.push("read_file")
    v.push("report")
    v.push("format")
    v.push("eval")
    v.push("apply")
    v.push("retry")
    v
}

/// Writes one line to standard output.
priv fn say(line: str) needs { std.sys.Stdio } fails { std.sys.IoError } {
    std.sys.Stdio.write_out(std.bytes.of_str("$line\n"))?
}

/// The name of `node`, from the store's attribute `name`.
priv fn name_of(node: u32) -> str needs { bloody_graph.Store } fails { bloody_graph.GraphError } {
    let one: Vec<Option<str>> = []
    bloody_graph.Store.attr([node], "name", mut one)?
    match one[0] {
        .Some(s) => s.clone(),
        .None => "?",
    }
}

/// The names of `nodes`, separated by commas.
priv fn list_of(nodes: [u32]) -> str needs { bloody_graph.Store } fails { bloody_graph.GraphError } {
    let text = ""
    for i in 0..nodes.len() {
        let name = name_of(nodes[i])?
        text = if i == 0 { name } else { "$text, $name" }
    }
    text
}

pub fn main() fails { std.sys.IoError, bloody_graph.GraphError } {
    provide { std.sys.Host } {
        let m = bloody_graph.Memory.new(10, calls())?
        let labels = names()
        for i in 0..labels.len() {
            bloody_graph.Memory.set_attr(mut m, i.to_u32(), "name", labels[i])
        }
        provide { bloody_graph.MemoryStore(m) } {
            let hits = bloody_graph.reach([2], 2, bloody_graph.Dir.In, bloody_graph.ANY_KIND)?
            say("Who reaches lex in 2 steps, backwards:")?
            for i in 0..hits.len() {
                let name = name_of(hits[i].node)?
                say("  $name, ${hits[i].steps} steps")?
            }
            match bloody_graph.shortest_path(0, 2, bloody_graph.Dir.Out, bloody_graph.ANY_KIND)? {
                .Some(path) => {
                    let text = list_of(path)?
                    say("Shortest path from main to lex: $text")?
                },
                .None => say("No path from main to lex")?,
            }
            say("Circles:")?
            let groups = bloody_graph.circles(bloody_graph.ANY_KIND)?
            for i in 0..groups.len() {
                let text = list_of(groups[i])?
                say("  $text")?
            }
        }
    }
}
```

Then run, from the same folder:

```sh
blood build bloody_graph.example.main -o example-bin
./example-bin
```

The output:

```text
Who reaches lex in 2 steps, backwards:
  lex, 0 steps
  parse, 1 steps
  format, 1 steps
  main, 2 steps
  load, 2 steps
  report, 2 steps
Shortest path from main to lex: main, parse, lex
Circles:
  eval, apply
  retry
```

The example is also the library's own test: `tools/check.sh` builds it and compares its output with `example/expected.txt`.

## Write your own store

A graph is read through the `Store` service, declared in `store.blood`. It has four functions:

- `node_count()`: how many nodes there are. Nodes are `0` to `node_count() - 1`.
- `links(nodes, dir, kind, out)`: the links of `nodes`, in direction `Dir.Out` or `Dir.In`, of one kind or of every kind for `ANY_KIND`. The answer fills `out`: the links of the i-th node are `out.to[out.off[i] .. out.off[i + 1]]`, with the kinds in `out.kind`.
- `copy()`: the whole graph at once, or `.None`. The library then asks `links` instead.
- `attr(nodes, key, out)`: one value per node for an attribute `key`, or `.None`. A store without attributes answers `.None` for every node.

A store is a `layer` that implements the service. This one keeps its links in a list:

```blood
namespace my.app

/// A store that keeps its links in a list.
priv layer ListStore(edges: Vec<(u32, u32, u16)>, count: u64): bloody_graph.Store {
    fn node_count() -> u64 { count }
    fn links(nodes: [u32], dir: bloody_graph.Dir, kind: u16, mut out: bloody_graph.Links) {
        out.off.clear()
        out.to.clear()
        out.kind.clear()
        out.off.push(0)
        for i in 0..nodes.len() {
            for e in 0..edges.len() {
                let (s, t, k) = edges[e]
                let (here, there) = if dir == bloody_graph.Dir.Out { (s, t) } else { (t, s) }
                if here == nodes[i] && (kind == bloody_graph.ANY_KIND || k == kind) {
                    out.to.push(there)
                    out.kind.push(k)
                }
            }
            out.off.push(out.to.len().to_u32())
        }
    }
    fn copy() -> Option<bloody_graph.Links> { .None }
    fn attr(nodes: [u32], key: str, mut out: Vec<Option<str>>) {
        out.clear()
        for i in 0..nodes.len() { out.push(.None) }
    }
}
```

Walks take the store from `provide`. Any function that calls them is marked `needs { bloody_graph.Store }`, and the root provides the layer:

```blood
pub fn main() fails { std.sys.IoError, bloody_graph.GraphError } {
    provide { std.sys.Host } {
        provide { ListStore(bloody_graph.fixture_links(), bloody_graph.fixture_nodes().to_u64()) } {
            let lines = bloody_graph.check()?
            if lines.len() == 0 {
                std.sys.Stdio.write_out(std.bytes.of_str("the store passes the check\n"))?
            }
            for i in 0..lines.len() {
                std.sys.Stdio.write_out(std.bytes.of_str("${lines[i]}\n"))?
            }
        }
    }
}
```

`check()` asks the store for the library's fixture graph (7 nodes, `fixture_links()`) in every direction and kind, and for the attributes. It returns one line per difference; an empty list means the store passes. Put the same check in a test file (`*_tests.blood`) to keep it passing:

```blood
test "my store passes the check" {
    provide { ListStore(bloody_graph.fixture_links(), bloody_graph.fixture_nodes().to_u64()) } {
        assert bloody_graph.check()?.len() == 0
    }
}
```

## Memory store

`Memory` is the store of this library, with no dependency outside Blood's standard library. Its links are two arrays grouped by node, one for the links that start at a node and one for the links that end at it, which is what `Dir.In` reads. `Memory.new(node_count, links)` takes `(from, to, kind)` triples and refuses a link to a node that is no node, a link of kind `ANY_KIND`, or more than 4294967295 links. `Memory.set_attr` sets an attribute of a node. Serve it with `provide { bloody_graph.MemoryStore(m) }`.

## Speed

`bench/` times the memory store on a generated graph of 200,000 nodes and 1,000,000 links, and on a sparse
one of 220,000 links with many small circles. On one Apple Silicon Mac with Blood 0.0.23, three runs on the
dense graph. An earlier version held the links and searched for circles with Blood's `graph` package; plain
arrays and a two-pass search of our own were faster, so the library has no dependency.

| Dense graph | with Blood's `graph` | now |
|---|---:|---:|
| building the store | 7.3-13.9 ms | 6.7-11.8 ms |
| `circles` | 21-28 ms | 13-18 ms |

`pagerank` with 100 iterations on the dense graph takes 178.8-180.5 ms.

`reach` over 3 steps (97 nodes found) takes 0.05-0.08 ms. On the sparse graph the store is built in 2.1-2.5 ms
and `circles` takes 6.8-7.9 ms.

## The three stores

The same graph in each store: 200,000 nodes and 1,000,000 links (the dense graph above). The walks are `reach` over 3 steps from 1,000 starts, `shortest_path` between two far nodes (8 links apart) and `circles`. `sqlite/tools/bench.sh` measures them, each store in a process of its own; the file or database is written in one process and measured in another, so its peak memory leaves out the writing. The numbers are the lowest and highest of three runs on one Apple Silicon Mac with Blood 0.0.23, macOS 27.2.1.

| | Memory | File | SQLite |
|---|---:|---:|---:|
| open (ms) | 11.1-13.2 | 0.1 | 39-41 |
| reach, 3 steps from 1,000 starts (ms) | 4.5-5.0 | 4.0 | 22.5-22.6 |
| shortest path (ms) | 2.3-2.5 | 2.3 | 50.6-50.8 |
| circles (ms) | 17.0-17.9 | 17.4-17.8 | 44.6-45.4 |
| peak memory (MB) | 49.1 | 27.2 | 34.4-34.5 |
| file size (MB) | - | 13.0 | 47.9 |

The answers agree: 102,837 nodes reached, a path of 8 links, 1 circle. "open" of the memory store is building it from
the links. Memory's peak includes the list of 1,000,000 links it is built from; the file and SQLite stores never hold
that list. Opening a file reads only its header; opening SQLite checks every link, which is most of its 40 ms.

Each store is opened in the same way: write it once, then open it for reading and serve it with `provide`:

```blood
// Memory: built from the links, in this program.
let m = bloody_graph.Memory.new(n, links)?
provide { bloody_graph.MemoryStore(m) } { /* the walks */ }

// File: written with `bloody_graph.write_graph(path)`, then mapped.
let f = bloody_graph.FileGraph.open(path)?
defer bloody_graph.FileGraph.close(move f)
provide { bloody_graph.FileStore(f) } { /* the walks */ }

// SQLite: written with `bloody_graph_sqlite.write_database(path)`, then opened. Needs `bloody_sqlite.DbFlat`.
let s = bloody_graph_sqlite.SqliteGraph.open(path)?
defer bloody_graph_sqlite.SqliteGraph.close(move s)?
provide { bloody_graph_sqlite.SqliteStore(s) } { /* the walks */ }
```

What each can and cannot do:

- **Memory** holds attributes: `Memory.set_attr` sets them, and they are not written anywhere. It is built from links in the program's memory and cannot be opened from a file, so the graph is as large as its links need in RAM.
- **File** is read in place, in the layout of `BGRAPH01`. It has no attributes: `attr` answers nothing for every node, because `write_graph` does not write them. It cannot be changed; a change means writing the file again.
- **SQLite** holds attributes in the table `attr`, which other tools add (the library reads them and never writes them). Each step of a walk is one query, so the graph is not held in memory. It needs the C library of `bloody-sqlite`, so the program needs `allow_ffi` and a C compiler. Changing it means changing the database with SQLite's own tools, then opening it again.

To use the SQLite store from GitHub, `sqlite/package.blood` names the commits it was made with: CORE for this
repository and SQLITE for `bloody-sqlite`. COMMIT is the commit you take the store from. Add them in this order:

```text
blood pkg add https://github.com/cajasmota/bloody-graph.git --name=bloody_graph --rev=CORE --caps Fs
blood pkg add https://github.com/cajasmota/bloody-sqlite.git --name=bloody_sqlite --rev=SQLITE --allow-ffi --caps Fs,Clock
blood pkg add https://github.com/cajasmota/bloody-graph.git --name=bloody_graph_sqlite --path=sqlite --rev=COMMIT --allow-ffi --caps Fs,Clock
```

Your `package.blood` needs `ffi: Ffi {}`, and `main` provides `bloody_sqlite.DbFlat` next to the store. Blood does
not keep compiled C, so every build compiles SQLite again (about 13 seconds more). To measure the three stores, run
`sqlite/tools/bench.sh`.

## Repository layout

- `store.blood`: the `Store` service. It is the one interface between the walks and a store.
- `reach.blood`, `paths.blood`, `rank.blood`: the walks. `memory.blood`: the in-memory store. `check.blood`: the check every store must pass.
- `*_tests.blood`: tests. `example/`: the example above. `bench/`: the measurement above.
- `sqlite/`: the SQLite store (`store.blood`) with its tests. `sqlite/bench/` and `sqlite/tools/bench.sh`: the table of the three stores.
- `tools/check.sh`: checks and tests the library, then builds the example and compares its output. Run it with `BLOOD` set to your Blood 0.0.23 compiler.
