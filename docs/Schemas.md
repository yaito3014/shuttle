# JSON Schemas and workspace v2

The schema files use JSON Schema Draft 2020-12. They ship under
`share/Shuttle/schemas` and can also be used directly from a checkout.

| Document | Schema |
| --- | --- |
| Workspace | [v1](../schemas/workspace-v1.schema.json) or [v2](../schemas/workspace-v2.schema.json) |
| Registry | [v1](../schemas/registry-v1.schema.json) or [v2](../schemas/registry-v2.schema.json) |
| Source lock | [lock-v1](../schemas/lock-v1.schema.json) |
| Resolution lock | [graph-v1](../schemas/graph-v1.schema.json) |

For online editor validation, pin `$schema` to the Shuttle version you use.
For example, Shuttle v0.6.2 can use the
[v0.6.2 workspace schema](https://yaito3014.github.io/shuttle/v0.6.2/workspace-v2.json).
The [`latest` URL](https://yaito3014.github.io/shuttle/latest/workspace-v2.json)
follows the highest stable version tag with schemas. The same URL layout
applies to the other schemas above. Use the filenames without `.schema`.

For offline validation, keep the six schema files together so their relative
references resolve, and use a relative `$schema` path from each document to
the matching file. Shuttle never downloads the hint. Workspace and
registry dispatch uses the numeric `schema_version` field. Locks retain
`schema: 1` and omit editor hints on generation. For generated locks,
configure file associations in your editor so updates retain completion.
Use the provider and schemas from the same revision. The v0.1.0 release
predates v2 and support for editor hints.

The v2 workspace and registry schemas describe the known settings and
requests of the Conan and vcpkg plugins. Plugins have their own releases, so
the schemas accept unknown fields and each plugin validates its own input.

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
`transforms`. Both schema versions accept exactly one of `revision` (full
commit hash), `tag` or `branch` for Git. Source locks retain the requested
[Git ref](Acquisition.md#git-tags-and-branches) in `ref` and the resolved
commit in `pin`. URL checksums remain mandatory.

The loader can combine v1 and v2 files through `includes` and `registries`.
Each file has its own version and resolves local paths from its directory.
As before, package names and aliases must be unique. Review the plan and
regenerate locks after migration. A v2 source record identifies the
selected source and its version when supplied. Installed configs are
captured separately by resolution locks with `SHUTTLE_LOCK_INSTALLED=VERIFY`.

## Plugin declarations

Schema v2 accepts named registry plugins in `registries`, backend settings
in `backends`, and candidates with `"kind": "backend"`. A backend candidate
names a registered `backend` and supplies a JSON `request` object. The
[plugin guide](Plugins.md) describes registration, callback arguments and
the lock fingerprints. A manifest cannot load plugin code.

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
- A [caller version range](Candidates.md#version-ranges-at-configure-time)
  can narrow the source choices for a package before its first build.
- An installed candidate enables an installed-first probe regardless of
  array position. It needs a fallback source and a canonical package name
  without aliases. Options on the source candidate apply only when Shuttle
  builds that source. An installed probe cannot be combined with options
  required by another package. A versioned selection requests that exact
  release from the native config. When a caller or a parent
  declares a different version expression, Shuttle uses the source to avoid
  running an incompatible native config. Required mapped components must
  expose their named targets. `SHUTTLE_ORIGIN_POLICY=SOURCE`
  disables probing. Script-mode planning and the explicit API use sources.
- A package cannot list only an installed candidate. Shuttle selects among
  source and backend candidates, and the probe only decides whether the
  selected source needs a build. Source policy, source overrides,
  script-mode planning and the explicit API all rely on that source. To
  take a package only from the system, leave it undeclared so CMake
  handles its lookup, and list it in `SHUTTLE_NATIVE_ALLOW` in strict
  workspaces. To prefer the system package on some platforms, keep a
  native source eligible next to the installed candidate. Shuttle builds
  it only where the probe fails or is skipped.

## Conditional candidates

In schema v2, put `when` on a source, backend or installed candidate in a workspace
or registry. A candidate without `when` is always eligible. For example,
these alternatives select different versions based on the C++ standard.

```json
{
  "schema_version": 2,
  "dependencies": {
    "Demo": {
      "candidates": [
        {"kind": "local", "path": "legacy", "version": "2.0", "when": {"CMAKE_CXX_STANDARD": {"lt": 14}}},
        {"kind": "local", "path": "modern", "version": "3.0", "when": {"CMAKE_CXX_STANDARD": {"gte": 14}}}
      ]
    }
  }
}
```

Supply inputs when loading the manifest. Use the same values for each
command, including script commands which start a fresh CMake process.

```sh
shuttle plan -DCMAKE_CXX_STANDARD=20 --log-level=DEBUG
shuttle configure -B build -DCMAKE_CXX_STANDARD=20
```

An object requires all its variables to match. Multiple operators on the
same variable must all match too. A flat array of objects accepts any
matching object. For example, the following condition accepts a Linux
build with either listed compiler, or a Windows build with modules enabled.

```json
{
  "when": [
    {"CMAKE_SYSTEM_NAME": "Linux", "TOOLSET": ["GNU", "Clang"]},
    {"CMAKE_SYSTEM_NAME": "Windows", "USE_MODULES": true}
  ]
}
```

| Predicate | Meaning |
| --- | --- |
| `"Linux"`, `11`, `true` | Shorthand for `eq` with a JSON scalar |
| `["GNU", "Clang"]` | Shorthand for `in` with a nonempty array of scalars |
| `eq`, `ne` | Case-sensitive string, numeric or boolean equality and inequality |
| `lt`, `lte`, `gt`, `gte` | Numeric comparisons with JSON numbers |
| `version_eq`, `version_ne`, `version_lt`, `version_lte`, `version_gt`, `version_gte` | CMake version comparisons with quoted versions of one to four numeric components |
| `in`, `not_in` | Membership or exclusion using scalar equality |
| `defined` | A boolean testing whether the variable exists |

Boolean literals recognize `ON`, `YES`, `TRUE`, `Y`, `1` and their false
counterparts `OFF`, `NO`, `FALSE`, `N`, `0` and the empty string, ignoring case.
Use a quoted string to compare the exact spelling.
An empty variable is defined, except for an empty `CMAKE_BUILD_TYPE`.
Shuttle treats that as absent because CMake can create an empty cache
entry after the first workspace load.

Every clause is checked. An undefined input is an error unless its predicate
includes `defined`. Use `{"defined": true, "gte": 14}` to exclude a candidate
when the input is absent. Use `{"defined": false}` in a separate clause for
an absent-input fallback, as in the
[conditional candidates example](../example/conditional_candidates/).

Use CMake variable identifiers made of letters, digits and underscores,
starting with a letter or underscore. Function arguments, match results
and names beginning with `SHUTTLE_`, `_SHUTTLE_` or `_shuttle_` are reserved.
Shuttle changes its own settings for operations such as offline cache
verification. Use project variables for feature flags. Conditions cannot read environment
variables directly, execute expressions, or nest logical operators.
For complex decisions, compute a boolean in trusted CMake code before
calling `shuttle_load_workspace()`. The first `project()` loads the provider before it
initializes languages. At that point Shuttle rejects `CMAKE_*_COMPILER`
and `CMAKE_*_FLAGS` inputs, including suffixes such as `_ID` and `_DEBUG`.
Their cached values can differ between the first and subsequent runs.
Use a stable project variable or pass `-DSHUTTLE_AUTO_WORKSPACE=OFF`
without setting `SHUTTLE_WORKSPACE`, then call `shuttle_load_workspace()`
after `project()`.

Filtering happens before version pins, ordering callbacks and solver
backtracking. A pin cannot enable an excluded release. At least one source
or backend must remain eligible. An installed probe requires an eligible
native source and cannot share an active package with a backend. Use
`--log-level=DEBUG` to see excluded candidate indices and failed input names.

Source and resolution locks include SHA-256 fingerprints of the presence
and exact value of every referenced input per package, including inputs
on excluded candidates. Use separate locks for different input sets.
Pass the same `-D` inputs to `ShuttleImport.cmake` when verifying a bundle.
Only use non-sensitive build settings as condition inputs.

## Validating changes

CMake checks the data it consumes and validates graph and source constraints.
For editor-style structural checks, CI uses a separate validator. With
`check-jsonschema` installed, run the same checks from the repository root.

```sh
check-jsonschema --check-metaschema schemas/*.schema.json
cmake -Dvalidator=check-jsonschema -P test/ValidateSchemas.cmake
```

No external validator is required to configure or consume Shuttle.
