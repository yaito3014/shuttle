# Importing a registry

A registry is a JSON object. Version 1 has a `candidates` map of
[collections](Candidates.md). Version 2 has a `dependencies` map of
[package declarations](Schemas.md). Both use numeric `schema_version`.
Workspace and registry versions can differ.
Put PACKAGES last in the imperative call. Use an explicit package list to import a subset. Include transitive
dependencies or provide them in the workspace. Omitting the list imports
every collection. Names and aliases must be unique across imports.

```json
{
  "schema_version": 1,
  "registries": {
    "team": {"path": "vendor/index.json", "packages": ["Codec"]},
    "public": {"url": "https://example.org/index.json", "sha256": "<64 lowercase hex digits>"}
  }
}
```

Local paths are relative to the declaring file. URL registries support
HTTPS and file URLs and require a pin. Selected collections in URL indexes
must use pinned sources without local patches or transformations. Only
import trusted metadata and sources. The full catalog digest is recorded
in each selected source record, including local catalogs. For a `.jsonc`
registry the digest covers the original bytes, including comments.

Workspace loading needs registry metadata even for PLAN. URL indexes use
the source mirror policy and a separate verified registries directory under
SHUTTLE_CACHE_DIR. Prime it with CREATE or PREFETCH before offline use.
Offline and read-only modes reject missing or damaged metadata. Bundles
include these indexes and local catalogs inside the workspace. Include the
local package sources in SHUTTLE_BUNDLE_INPUTS.

For an imperative project, install a catalog at
`<prefix>/share/shuttle/registries/team.json` or `team.jsonc` and set
`CMAKE_PREFIX_PATH`. Named lookup searches for `team.json` across the
prefixes first, then `team.jsonc`.

```cmake
shuttle_find_registry(index team)
shuttle_import_registry(FILE "${index}" PACKAGES Codec)
# Or use shuttle_import_registry(URL "${url}" SHA256 "${hash}" PACKAGES Codec)
shuttle_select_candidates()
find_package(Codec REQUIRED)
```

Load the provider at project initialization when using find_package.
The imperative API also works in script mode for planning and prefetch.
