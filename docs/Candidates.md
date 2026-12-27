# Selecting releases

For the unified dependency array format see [workspace v2](Schemas.md).
The following examples use v1 and the imperative API.

Add a `candidates` object next to `packages` in a schema 1 workspace.
Each key owns one identity. Release keys are numeric CMake versions.
Each value has either a local path or a pinned source and may declare
the other package fields including requirements. Define aliases and ID
once per collection.

```json
{
  "schema_version": 1,
  "candidates": {
    "Codec": {
      "id": "demo.codec",
      "aliases": ["CodecLegacy"],
      "versions": {
        "1.9": {"path": "old"},
        "1.10": {"path": "current"}
      }
    }
  }
}
```

The workspace loader collects all included declarations before selecting.
For imperative use call `shuttle_register_candidates(name json BASE_DIR dir)`
for each collection, then `shuttle_select_candidates()` before the first lookup.
`shuttle_list_candidates(out name)` returns the available versions.

`SHUTTLE_CANDIDATE_ORDER` defaults to HIGHEST. LOWEST reverses that preference.
Set `SHUTTLE_ORDER_CALLBACK` to a CMake function taking the output variable,
canonical name and ordered list. Return a permutation in the parent scope.
An exact `SHUTTLE_PIN_<canonical-name>` bypasses reordering. Use a bootstrap
script to define callbacks before loading a workspace.

V1 collections always use the selected source. Installed-first probing remains
available for single registrations outside collections. Local release locks
track the workspace-relative source path. Source contents remain under version control.

## Version ranges at configure time

Before a package creates targets, a `find_package()` version range can
exclude the source selected at workspace load. Shuttle then tries the
remaining eligible sources for that package in the original order. Each
must satisfy the range and the declared graph with all other releases held
fixed. For example, `find_package(Catch2 3.14...3.16 REQUIRED CONFIG)` selects
3.15.3 over 3.16.1 because the inclusive upper bound is 3.16.0.

If no source satisfies the range, the selection stays unchanged. Once Shuttle
creates targets, later requests through any alias must accept that release.
Pins, verified source locks, graph locks and resolved backend batches keep
their original selections.

Script commands such as `shuttle plan` and `shuttle lock` run without the
consumer's CMake calls. To reproduce a range-driven choice in those commands,
pass the same pin (for example, `-DSHUTTLE_PIN_Catch2=3.15.3`) to both the
script and configure steps.

## Constraint search

Collections enable deterministic selection over every declared package.
Declare requirements in each release's `requires` object or on existing
workspace members. All listed names are workspace members, including
releases that no application currently requests. The solver visits identities
in stable hash order. Default `SHUTTLE_STRATEGY=SOLVE` checks assigned
edges against CMake compatibility policies, exact options and cycles,
then tries the next release when a partial assignment fails. Set GREEDY to
stop at the first incompatible assignment. The default limit is 10,000
candidate attempts per selection. Set `SHUTTLE_MAX_ATTEMPTS` to adjust it.

For example, a requirement of `{"Codec":{"version":"1...<1.10"}}` in the
example above selects 1.9. A pin of 1.10 makes the same graph unsatisfiable.
Use the PLAN script action or `SHUTTLE_TRACE_FILE` for diagnostics.
Use PLANNED or STRICT to apply edge options before building sources.
INCREMENTAL checks declared constraints during search and retains on-demand
option registration. Set SHUTTLE_SCRATCH_DIR to a writable directory when
running script-mode version checks from a read-only working directory.
Undeclared requests, arbitrary package code, build failures and target-backed
components do not participate in backtracking. Use separate build trees for
incompatible graphs.
