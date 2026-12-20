# Upgrading Shuttle

The default install contains the SDK and CLI. The [guide for installed
users](Installed.md) is available through `--component Docs`. Other
documentation, examples, benchmarks and test fixtures stay in the checkout.
Use a fresh prefix if you want a clean install. Reinstalling over an older
version leaves files from the previous installation in place.

1. Keep a copy of the previous provider directory. Replace the full module tree,
   including the templates. Set `CMAKE_PROJECT_TOP_LEVEL_INCLUDES` to the new
   absolute path and reconfigure the existing build.
2. Schema 1 registrations and incremental discovery remain the defaults.
   Enable manifest imports, planning, source locks and mapped FetchContent
   individually. A repository moving to strict resolution should inspect the
   trace in planned mode first and declare its missing edges.
3. Verify existing source locks with `VERIFY`. Run `DIFF` for an existing graph
   lock before an explicit update. Review changes to inputs, options, tools
   and selected origins. Normal configuration leaves lockfiles unchanged.
4. For local development, point `SHUTTLE_SOURCE_DIR_<name>` at a prepared tree.
   Source locks require explicit `SHUTTLE_ALLOW_OVERRIDES=ON` for this.
   Resolution locks require canonical inputs. Keep developer builds separate.
5. Use `VERIFY_CACHE` to check prepared data. Old entries without a tree
   checksum can be read in ordinary mode. Run `PREFETCH` with
   `SHUTTLE_VERIFY_CACHE=ON` on a writable cache with the inputs available to
   repopulate incomplete or corrupt entries. Use a fresh private build tree
   if a project modified its private copies.

The upgrade test extracts the original provider and example from commit
`1258d34`, rebuilds the same consumer with the new provider and checks a
frozen schema 1 source lock. Archive-only distributions skip the history test.

## Provider discovery

Supplying `ShuttleProvider.cmake` through `CMAKE_PROJECT_TOP_LEVEL_INCLUDES`
now loads the nearest workspace during the first `project()` call. You can
remove a redundant `shuttle_load_workspace()` call in a provider-based consumer.
Define candidate ordering callbacks and set source overrides before `project()`.

If you need to register packages first, set `SHUTTLE_AUTO_WORKSPACE` to `OFF`
before `project()` and call `shuttle_load_workspace()` after registration.
Leave `SHUTTLE_WORKSPACE` unset in this case because an explicit directory
always loads at bootstrap. Including `Shuttle.cmake` directly still leaves
discovery to the caller by default.

## Workspace v2

See the [migration table](Schemas.md) for the optional v2 format and
editor setup. Existing v1 documents continue to work without edits.

## Moving to candidate collections and verified caches

Existing workspaces can retain fixed registrations. Introduce a collection
per identity with multiple available releases. Keep aliases and identity
at the collection level and move source details into each release. Inspect
PLAN and review UPDATE when changing releases, catalogs or transformations.
Use the full installed module directory, including shuttle/Archive.cmake,
for bundle import.

New tree digests are versioned. Existing unprefixed entries keep legacy
verification. Use separate cache roots when sharing with older Shuttle
versions. Check [portable file names](Acquisition.md) before bundling.
Use ordinary package names for aliases and IDs, avoiding registration
keywords such as SOURCE and TARGET in those values.
