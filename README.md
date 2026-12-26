# bloody-graph

A Blood library that walks over a graph that somebody else stores. It reads links and never writes them. Your program keeps the graph, in memory or in files, and this library answers the questions: what can be reached, what is the shortest path, which nodes form circles.

Blood 0.0.23. No C code.

## What it can do

- **`reach`**: every node within `n` links of some starting nodes, following links forwards (`Dir.Out`) or backwards (`Dir.In`), with one link kind or every kind (`ANY_KIND`). Each node comes once, with the fewest links it takes to reach it.
- **`shortest_path`**: the nodes of a shortest path between two nodes, both ends included, or nothing when there is no path.
- **`circles`**: the groups of nodes that reach each other (strongly connected parts). A single node is a circle only when it links to itself.
- **`Memory`**: a graph held in memory, with attributes such as `name` for each node, built from a list of links.

## What it cannot do

- It only reads. There is no adding or removing of links or nodes through this library.
- No PageRank, no centrality, and no link weights. A link has a kind, a number from 0 to 65534; that is a label, not a weight.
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
    entry: "bloody.graph.example.main"
    deps: [Dep { name: "bloody_graph", source: .Path { path: "bloody-graph" } }]
}
```

Create `main.blood`:

```blood
namespace bloody.graph.example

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
priv fn name_of(node: u32) -> str needs { bloody.graph.Store } fails { bloody.graph.GraphError } {
    let one: Vec<Option<str>> = []
    bloody.graph.Store.attr([node], "name", mut one)?
    match one[0] {
        .Some(s) => s.clone(),
        .None => "?",
    }
}

/// The names of `nodes`, separated by commas.
priv fn list_of(nodes: [u32]) -> str needs { bloody.graph.Store } fails { bloody.graph.GraphError } {
    let text = ""
    for i in 0..nodes.len() {
        let name = name_of(nodes[i])?
        text = if i == 0 { name } else { "$text, $name" }
    }
    text
}

pub fn main() fails { std.sys.IoError, bloody.graph.GraphError } {
    provide { std.sys.Host } {
        let m = bloody.graph.Memory.new(10, calls())?
        let labels = names()
        for i in 0..labels.len() {
            bloody.graph.Memory.set_attr(mut m, i.to_u32(), "name", labels[i])
        }
        provide { bloody.graph.MemoryStore(m) } {
            let hits = bloody.graph.reach([2], 2, bloody.graph.Dir.In, bloody.graph.ANY_KIND)?
            say("Who reaches lex in 2 steps, backwards:")?
            for i in 0..hits.len() {
                let name = name_of(hits[i].node)?
                say("  $name, ${hits[i].steps} steps")?
            }
            match bloody.graph.shortest_path(0, 2, bloody.graph.Dir.Out, bloody.graph.ANY_KIND)? {
                .Some(path) => {
                    let text = list_of(path)?
                    say("Shortest path from main to lex: $text")?
                },
                .None => say("No path from main to lex")?,
            }
            say("Circles:")?
            let groups = bloody.graph.circles(bloody.graph.ANY_KIND)?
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
blood build bloody.graph.example.main -o example-bin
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
priv layer ListStore(edges: Vec<(u32, u32, u16)>, count: u64): bloody.graph.Store {
    fn node_count() -> u64 { count }
    fn links(nodes: [u32], dir: bloody.graph.Dir, kind: u16, mut out: bloody.graph.Links) {
        out.off.clear()
        out.to.clear()
        out.kind.clear()
        out.off.push(0)
        for i in 0..nodes.len() {
            for e in 0..edges.len() {
                let (s, t, k) = edges[e]
                let (here, there) = if dir == bloody.graph.Dir.Out { (s, t) } else { (t, s) }
                if here == nodes[i] && (kind == bloody.graph.ANY_KIND || k == kind) {
                    out.to.push(there)
                    out.kind.push(k)
                }
            }
            out.off.push(out.to.len().to_u32())
        }
    }
    fn copy() -> Option<bloody.graph.Links> { .None }
    fn attr(nodes: [u32], key: str, mut out: Vec<Option<str>>) {
        out.clear()
        for i in 0..nodes.len() { out.push(.None) }
    }
}
```

Walks take the store from `provide`. Any function that calls them is marked `needs { bloody.graph.Store }`, and the root provides the layer:

```blood
pub fn main() fails { std.sys.IoError, bloody.graph.GraphError } {
    provide { std.sys.Host } {
        provide { ListStore(bloody.graph.fixture_links(), bloody.graph.fixture_nodes().to_u64()) } {
            let lines = bloody.graph.check()?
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
    provide { ListStore(bloody.graph.fixture_links(), bloody.graph.fixture_nodes().to_u64()) } {
        assert bloody.graph.check()?.len() == 0
    }
}
```

## Memory store

`Memory` is the store of this library, with no dependency outside Blood's standard library. Its links are two arrays grouped by node, one for the links that start at a node and one for the links that end at it, which is what `Dir.In` reads. `Memory.new(node_count, links)` takes `(from, to, kind)` triples and refuses a link to a node that is no node, a link of kind `ANY_KIND`, or more than 4294967295 links. `Memory.set_attr` sets an attribute of a node. Serve it with `provide { bloody.graph.MemoryStore(m) }`.

## Speed

`bench/` times the memory store on a generated graph of 200,000 nodes and 1,000,000 links (dense), and on one of 220,000 links (sparse, many small circles). On one Apple Silicon Mac with Blood 0.0.23, three runs each. "Before" is the store as it was before this change, measured on the same machine; "now" is the store with plain arrays.

| Dense graph | Earlier README | Before (median, range) | Now (median, range) |
|---|---|---|---|
| building the store | 7-13 ms | 10.6 ms (10.2-17.3) | 11.0 ms (10.7-11.2) |
| `reach` over 3 steps (97 nodes found) | 0.05-0.10 ms | 73 µs (69-112) | 78 µs (73-79) |
| `circles` | 21-27 ms | 20.1 ms (19.7-24.2) | 20.7 ms (20.2-21.0) |

On the sparse graph, building the store takes 2.8 ms (2.7-3.0) before and 3.3 ms (3.2-3.3) now.

## Repository layout

- `store.blood`: the `Store` service. It is the one interface between the walks and a store.
- `reach.blood`, `paths.blood`: the walks. `memory.blood`: the in-memory store. `check.blood`: the check every store must pass.
- `*_tests.blood`: tests. `example/`: the example above. `bench/`: the measurement above.
- `tools/check.sh`: checks and tests the library, then builds the example and compares its output. Run it with `BLOOD` set to your Blood 0.0.23 compiler.
