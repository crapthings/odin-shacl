# Bounded SHACL Core profile, version 0.1

This document defines the public behavior of the first `odin-shacl` profile.
It is a deliberately small interoperable subset of SHACL Core, not a claim of
full SHACL or SHACL-SPARQL conformance.

## Inputs and graph scope

`validate` accepts two borrowed default-graph slices of valid RDF 1.1 triples:
the data graph and the shapes graph. It performs no file, URL, SPARQL, network,
or storage access, does not retain input terms, and does not mutate either
graph.

The shapes graph may contain arbitrary non-SHACL annotation triples. A
participating Node Shape or Property Shape that uses an unrecognized SHACL
predicate fails with `Unsupported_Shape`; it is never silently skipped.

## Supported shape surface

| Surface | Behavior |
| --- | --- |
| Node Shapes | Nodes explicitly typed `sh:NodeShape`. A shape without a supported target has no focus nodes. |
| Targets | `sh:targetClass`. A focus node has an explicit `rdf:type` equal to the target class, or a type linked to it through the data graph's `rdfs:subClassOf` transitive closure. |
| Property paths | Exactly one `sh:path`, which must be an IRI. Values are the distinct objects of matching default-graph triples. |
| Cardinality | One `sh:minCount` and/or `sh:maxCount`, each a non-negative `xsd:integer` that fits the profile's bounded input scale. |
| Datatype | `sh:datatype xsd:string` or `sh:datatype xsd:integer`. Integer values must have an XML Schema integer lexical form. |
| Node kind | `sh:IRI`, `sh:BlankNode`, or `sh:Literal`. |

The report has the SHACL-aligned fields represented by `Result`: focus node,
result path, optional value node, source property shape, constraint component,
and fixed default severity `sh:Violation`. Results are sorted by focus node,
path, component, source shape, and value. The report owns every term string.

## Explicit exclusions

The profile rejects rather than ignores: `sh:targetNode`, target-subject/object
forms, implicit class targets, sequence/alternative/inverse/repetition paths,
all unsupported Core constraint components, logical/nested/recursive shapes,
custom messages and severities, deactivation, rules, SHACL-SPARQL, JavaScript,
and custom constraint components. Named graphs are not accepted by the triple
slice API.

It also does not infer RDF or RDFS facts. Applications that need inference pass
an immutable, application-owned closure as the data slice and retain the
profile boundary in their own integration test.

## Limits and failures

All limits have finite defaults when their option field is zero:

| Option | Default |
| --- | ---: |
| `max_data_triples` | 100,000 |
| `max_shape_triples` | 20,000 |
| `max_node_shapes` | 1,024 |
| `max_focus_nodes` | 100,000 |
| `max_class_steps` | 4,096 |
| `max_results` | 10,000 |

Negative options, invalid RDF triples, malformed shapes, unsupported SHACL,
allocation failure, and any exceeded limit return a non-`None` `Error_Code`.
On every error the report is reset to an empty, non-conforming value; no partial
report is exposed. A successful validation returns `None` whether or not the
data conforms; read `Report.conforms` for the semantic result.
