# Compatibility policy

`odin-shacl` is independently versioned. Applications and Garden integration
gates must pin a release of this repository and its `odin-rdf` dependency; they
must not treat a moving branch as a compatibility promise.

## Version 0.1 profile

The first release is built and tested against `odin-rdf` v0.33.0. Its public
contract is the bounded profile in [profile.md](profile.md), including report
ownership, ordering, error behavior, and finite default limits.

Until a 1.0 release, a minor release may add a new explicit profile construct
or report field and a patch release may correct a documented behavior. Any
change to a supported constraint's interpretation, target selection, result
identity/order, ownership, limits, or error behavior requires a changelog
entry, focused component tests, and an updated Garden fixture before release.

Unsupported SHACL features are not an implied future compatibility promise.
They continue to return `Unsupported_Shape` until a versioned profile and test
fixture explicitly add them.
