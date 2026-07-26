# odin-shacl

[![SHACL profile](https://img.shields.io/badge/SHACL-bounded_Core-2563eb)](docs/profile.md)
![Platforms](https://img.shields.io/badge/platforms-Linux_%7C_macOS_%7C_Windows-475569)
[![License: MIT](https://img.shields.io/badge/license-MIT-f59e0b)](LICENSE)

`odin-shacl` validates RDF data against an explicit, resource-bounded SHACL
Core profile and returns deterministic, owned validation reports. It is a
validation component: it has no reasoner, SPARQL, graph-store, file, or network
dependency.

## First profile

The initial profile supports Node Shapes with:

- `sh:targetClass`, including the `rdfs:subClassOf` hierarchy present in the
  supplied data graph;
- simple IRI `sh:path` property shapes;
- `sh:minCount`, `sh:maxCount`, `sh:datatype` for `xsd:string` and
  `xsd:integer`, and `sh:nodeKind` for `sh:IRI`, `sh:BlankNode`, and
  `sh:Literal`.

It deliberately rejects complex paths, other Core components, custom
severities/messages, recursive or nested shapes, SHACL-SPARQL, and extension
components. Rejecting unsupported semantics is intentional: an application
must never receive a false "conforms" result because a constraint was ignored.
See the [profile](docs/profile.md) for exact behavior and limits.

## API shape

```odin
import shacl "path/to/odin-shacl/shacl"

report: shacl.Report
defer shacl.destroy(&report)

err := shacl.validate(data_triples, shape_triples, &report, {
    max_data_triples  = 10_000,
    max_shape_triples = 2_000,
    max_results       = 1_000,
})
if err != .None {
    // The inputs are invalid, exceed a resource limit, or use an unsupported
    // SHACL feature. The report is empty on this path.
}
if !report.conforms {
    // report.results is sorted and owns all RDF term strings.
}
```

Input slices are borrowed only for the `validate` call. `Report` copies every
term it exposes, so it remains valid after parser buffers and input collectors
are released. A completed validation with violations returns `Error_Code.None`;
only malformed, unsupported, or bounded-resource failures return an error.

## Boundaries

- Parse RDF using `odin-rdf` (or provide application-owned `rdf.Triple`
  values); this repository does not own syntax parsing.
- Optional RDFS/OWL closure belongs upstream in `odin-reasoner`. Validation
  never materializes or mutates the data graph.
- Validation-report serialization, CLI flags, and transport are application
  concerns until a stable workflow demonstrates their common contract.

## Development

With a sibling checkout of `odin-rdf`:

```sh
odin test shacl -collection:odin-rdf=../odin-rdf
odin check shacl -no-entry-point -collection:odin-rdf=../odin-rdf -vet -warnings-as-errors
```

The cross-project fixture and release-qualified validation gate live in
[`odin-garden`](https://github.com/crapthings/odin-garden) once this profile is
released.
