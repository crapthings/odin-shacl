# Changelog

This project follows [Semantic Versioning](https://semver.org/).

## Unreleased

## 0.1.0 - 2026-07-26

- Introduce the bounded SHACL Core validation profile: `sh:NodeShape`,
  `sh:targetClass`, simple IRI property paths, cardinality, `xsd:string` and
  `xsd:integer` datatype checks, and IRI/blank-node/literal node kinds.
- Return sorted, owned reports with explicit resource-limit, malformed-shape,
  and unsupported-profile failures. No constraint is silently ignored.
