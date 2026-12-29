# Shuttle architecture and API boundaries

This is a guide to the current implementation. The [design](DESIGN.md)
also explores future strategies. The [adoption guide](Adoption.md) covers
consumer workflows and command lines.

## Entry points

Use `ShuttleProvider.cmake` at the top-level project hook for automatic
discovery. Use `Shuttle.cmake` or `find_package(Shuttle CONFIG REQUIRED)`
for explicit integration under a parent. Both paths load the module definitions
from one place before running workspace or lock hooks.

The public CMake surface is grouped by what a call can change.

| Operation | API | Effect |
| --- | --- | --- |
| Register | `shuttle_load_workspace`, `shuttle_register_source`, `shuttle_register_dependency`, `shuttle_require_options` | Declare identities, source candidates and build requirements |
| Discover | `shuttle_find_registry`, `shuttle_import_registry`, `shuttle_register_candidates`, `shuttle_list_candidates` | Locate and import candidate metadata or inspect a collection |
| Select | `shuttle_select_candidates` | Solve pending collections, then bind each selected release |
| Cache | `shuttle_cache_status`, `shuttle_binary_key`, `shuttle_publish_binary`, `shuttle_restore_binary` | Inspect sources, identify an installed tree, publish or restore an artifact |
| Inspect | `shuttle_plan`, `shuttle_get_selection`, `shuttle_get_result`, `shuttle_explain` | Return a proposed graph, an existing selection or a request result |
| Resolve | `shuttle_find_package`, `shuttle_try_resolve` | Can run package code and create targets. The latter returns false for an unmanaged name. |
| Prepare | `shuttle_prefetch`, `shuttle_prepare_context` | May acquire and verify sources. Context preparation also records a build role and creates private copies of acquired inputs. |
| Integrate | `shuttle_add_external`, `shuttle_map_content` | Create an external build or declare a name mapping for the optional FetchContent hook |
| Checkpoint | `shuttle_source_lock`, `shuttle_verify_sources`, `shuttle_resolution_lock` | Compute or verify records. Explicit tool and graph actions own lockfile writes. |

`ShuttleTool.cmake` and `ShuttleImport.cmake` are the supported script entry
points. Bundle export loads its implementation only for the BUNDLE action.
The CLI uses a private module under `cmake/cli/` for command dispatch, help
and argument forwarding. Shuttle command handlers own workspace and
dependency behavior. The provider callback, redirect templates, individual
modules under `cmake/shuttle/`, names starting with `_shuttle_` and global
property keys are internal. Callers should use the public queries to
inspect selections.

## Where state belongs

| Lifetime | Owner | Rule |
| --- | --- | --- |
| Registration | Registry | Capture the canonical name, aliases, identity, source and override origin together. A variable in a later directory cannot relabel the registered source. |
| Plan inspection | Graph | Walk the declared graph using local traversal state. Calculate effective options with the same conflict checks used by configuration. Inspection leaves the live selection and options alone. |
| Active plan | Graph and Registry | Planned and strict workspace loads apply compatible options to each package. Components belong to the declaring parent and dependency pair. |
| Package selection | Resolver and Installed | The first successful materialization establishes the origin and targets. All requests through aliases share that identity. |
| Request | Requests and Records | Evaluate the requested version and components on each call. A failed request can coexist with a usable selection. |
| Prepared sources | Acquire | Shared entries contain verified inputs. Each build uses its own working copy. |
| Replay | Lock and Replay | Check locked inputs before acquisition. Compare the effective graph, including JSON field types, at the end of configuration. |

### Example of a shared dependency

Suppose `Viewer` requires `Codec` with component `extras` and option
`ENABLE_EXTRAS=ON`. Another consumer requests only `Codec`.

1. `shuttle_plan(plan)` reports the option without enabling it in an
   incremental build. Planned and strict workspace loads apply it before
   configuring the source.
2. The viewer's request requires `extras`, even if its CMake call lists
   that component as optional. This also holds for an installed candidate.
3. The other consumer can still use the base package if `extras` is absent.
   Both consumers see one configuration of the library. A second explicit
   value of `ENABLE_EXTRAS=OFF` would be a configuration conflict.

## Review findings and extension points

- Keep registry and planning logic independent of provider argument parsing.
  JSON structure and scalar types are checked in the shared JSON helpers.
  CMake's own config version policies still determine source compatibility.
- The installed probe can create targets before it reports failure. Shuttle
  checks for detectable target side effects. Arbitrary third-party changes to
  cache variables and the filesystem remain outside its rollback guarantees.
- Catalog and Candidates own discovery. Solver checks tentative assignments
  in nested scopes. A successful choice becomes a registration before graph
  validation and materialization. Bound identities stay fixed.
- Binary cache operations consume explicit keys and paths. The caller owns
  publication timing, trust and the native package lookup after restore.
- Keep request-result reporting, source verification, lock comparisons and
  target visibility checks common across strategies. Compare new behavior
  against the inspection, origin, edge, graph and materialization fixtures.
