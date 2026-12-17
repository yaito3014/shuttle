# JSON Schemas and workspace v2

The schema files use JSON Schema Draft 2020-12. They ship under
`share/Shuttle/schemas` and can also be used directly from a checkout.

| Document | Schema |
| --- | --- |
| Workspace | [v1](../schemas/workspace-v1.schema.json) or [v2](../schemas/workspace-v2.schema.json) |
| Registry | [v1](../schemas/registry-v1.schema.json) or [v2](../schemas/registry-v2.schema.json) |
| Source lock | [lock-v1](../schemas/lock-v1.schema.json) |
| Resolution lock | [graph-v1](../schemas/graph-v1.schema.json) |

Use a relative `$schema` path from each document to the matching file.
If using a URL, pin it to the revision of Shuttle that you use. The six
files reference each other by relative path. Vendor the entire directory
for offline completion. Shuttle never downloads the hint. Workspace and
registry dispatch uses the numeric `schema_version` field. Locks retain
`schema: 1` and omit editor hints on generation. For generated locks,
configure file associations in your editor so updates retain completion.
Use the provider and schemas from the same revision. The v0.1.0 release
predates v2 and support for editor hints.

## JSON with comments

Name the root file `workspace.jsonc` to use line and block comments.
Shuttle rejects a directory containing both `workspace.json` and
`workspace.jsonc`. Give the full filename in `includes` and registry paths.
JSON and JSONC files can be mixed and use the same schemas.

```jsonc
{
  "$schema": "./tools/shuttle/schemas/workspace-v2.schema.json",
  "schema_version": 2,
  // Each package maintains its own dependencies.
  "includes": ["codec/dependencies.jsonc", "viewer/dependencies.json"]
}
```

Shuttle uses CMake's native JSON parser. Use double quotes and omit
trailing commas. The schema test runner converts JSONC objects to JSON
before validation. Generated source and resolution locks remain strict JSON.

## Try the same app with either schema

Run these commands from a checkout. The [v2 workspace](../example/workspace_v2/workspace.json)
uses the same targets and application as the [v1 example](../example/use_provider/workspace.json).

```sh
cmake -S example/use_provider/app -B build/v2 -G Ninja \
  -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES="$PWD/cmake/ShuttleProvider.cmake" \
  -DSHUTTLE_WORKSPACE="$PWD/example/workspace_v2" \
  -DSHUTTLE_RESOLUTION=STRICT
cmake --build build/v2
ctest --test-dir build/v2 --output-on-failure
```

## Migrating a declaration

| v1 | v2 |
| --- | --- |
| `packages.Foo.path` | Add a `local` candidate under `dependencies.Foo.candidates` |
| `dependencies.Foo.source` | Put the source object directly in the candidate array |
| `candidates.Foo.versions` | Move each version key into its source object as a string field called `version` |
| `components: ["core=demo::actual"]` | Use `"components": {"core": "demo::actual"}` |
| `prefer_installed: true` | Add `{"kind":"installed"}` alongside at least one source |

The package owns `id`, `aliases`, `target`, `compatibility` and `components`.
The target defaults to `Foo::Foo`. Components without a mapping default
to `<target>::<component>`. Put `requires` on the package when all sources
share it, or on individual candidates when the dependency graph varies.
Defining it at both levels is an error. Each source may supply its own
`options` and `adapter`. Acquired sources also support `patches` and
`transforms`. Git revisions and URL checksums remain mandatory.

The loader can combine v1 and v2 files through `includes` and `registries`.
Each file has its own version and resolves local paths from its directory.
As before, package names and aliases must be unique. Review the plan and
regenerate locks after migration. A v2 source record identifies the
selected source and its version when supplied. Installed configs are
captured separately by resolution locks with `SHUTTLE_LOCK_INSTALLED=VERIFY`.

## Selecting a candidate

- HIGHEST is the default for `SHUTTLE_CANDIDATE_ORDER`. LOWEST reverses
  the version preference. Unversioned alternatives come after numbered ones.
  Equal version strings use array order. DECLARED tries v2 sources in the
  order written. V1 version maps retain their default ordering in that mode.
- Pins filter by version, leaving all sources for that version available.
  An ordering callback operates on distinct version strings, with
  `unversioned` representing sources without version metadata.
- A missing local checkout can be skipped during search. Selection can
  backtrack across incompatible requirements before any source runs.
  Acquisition, checksum and build errors stop the build.
- An installed candidate enables an installed-first probe regardless of
  array position. It needs a fallback source, a canonical package name
  without aliases and no source options. A versioned selection requests
  that exact release from the native config. When a caller or a parent
  declares a different version expression, Shuttle uses the source to avoid
  running an incompatible native config. Required mapped components must
  expose their named targets. `SHUTTLE_ORIGIN_POLICY=SOURCE`
  disables probing. Script-mode planning and the explicit API use sources.

## Validating changes

CMake checks the data it consumes and validates graph and source constraints.
For editor-style structural checks, CI uses a separate validator. With
`check-jsonschema` installed, run the same checks from the repository root.

```sh
check-jsonschema --check-metaschema schemas/*.schema.json
cmake -Dvalidator=check-jsonschema -P test/schema/Run.cmake
```

No external validator is required to configure or consume Shuttle.
