# Shuttle

Shuttle is a CMake dependency provider. Register packages once and use ordinary
`find_package()` and `target_link_libraries()` calls in consumers. Requires CMake 3.24 or later.

See the [adoption guide](docs/Adoption.md) for source and graph locks, planning,
offline bundles, diagnostics, external builds and platform coverage. The
[upgrade guide](docs/Upgrade.md) covers migration and cache recovery.

## Try it

Run the [CMake-only workflow](example/pure_cmake/Run.cmake) with a single command.

```sh
cmake -P example/pure_cmake/Run.cmake
```

It selects compatible releases from a local catalog, locks and transforms
a pinned header, publishes an install tree, and consumes it offline in a
second process. Both processes run with an empty tool search path.
This path needs no Git, shell helper, compiler or separate resolver.

For a compiled consumer, configure and build the [codec example](example/use_provider/README.md).

```sh
cmake -C shuttle.cmake -S example/use_provider -B build/example -G Ninja
cmake --build build/example
```

The application requests components through CMake and links the package target.

```cmake
find_package(codec 1 CONFIG REQUIRED COMPONENTS core headers)
target_link_libraries(app PRIVATE example::codec)
```

The application also links the viewer library, which uses the codec privately.
The codec library exports `example::codec::core` and `example::codec::headers`.
The same request works against a relocated installation without Shuttle.

## Install and bootstrap

Run these commands from a Shuttle checkout. The default install includes
both the SDK and the CLI. The example stays in the checkout.

```sh
cmake -S . -B build/shuttle -DBUILD_TESTING=OFF
cmake --install build/shuttle --prefix "$PWD/build/tools"
export PATH="$PWD/build/tools/bin:$PATH"
shuttle --version
shuttle configure -S example/use_provider/app -B build/app
cmake --build build/app
ctest --test-dir build/app --output-on-failure
```

For a CMake-only installation, add `--component SDK` to the install command.
This installs `shuttle.cmake`, the CMake modules and templates, JSON schemas
and the license under `share/Shuttle`. To add the CLI later, run
`cmake --install build/shuttle --prefix "$PWD/build/tools" --component CLI`.
The `CLI` component installs launchers in `bin` that require the SDK in the
same prefix and run CMake from `PATH`.

To install the [guide for installed users](docs/Installed.md) into the same
prefix, run `cmake --install build/shuttle --prefix "$PWD/build/tools" --component Docs`.

On Windows, add the installation's `bin` directory to `PATH`. Run
`shuttle.cmd` in Command Prompt or `shuttle.ps1` in PowerShell. You can also
run the launcher directly from `bin/` in a checkout.

To adopt Shuttle in an existing CMake project, run `shuttle init` from the
directory you want to use as the workspace root. Add your dependencies to
the generated `workspace.json`, then run `shuttle configure -B build`.

Both `shuttle configure` and `cmake -C /path/to/shuttle.cmake` enable the
provider and discover the nearest workspace starting at the configured
source directory. A consumer only needs its normal `find_package()` calls.
The build tree remembers the provider, so subsequent builds work with
ordinary CMake commands. Use `-DSHUTTLE_WORKSPACE=/path/to/root` to select a
different workspace or `-DSHUTTLE_AUTO_WORKSPACE=OFF` for manual registration.

Run `shuttle --help` for [planning, locking and cache commands](docs/Adoption.md#command-line-helper).
Add `--log-level=VERBOSE` for progress or `--log-level=DEBUG` for
[dependency decisions](docs/Adoption.md#diagnostic-output).
To vendor the helper, copy `shuttle.cmake` alongside the entire `cmake/` directory.

You can also supply the provider directly, including for a nested project.

```sh
cmake -S example/use_provider/app -B build/nested \
  -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES="$PWD/cmake/ShuttleProvider.cmake"
```

During the first `project()` call, the provider loads the nearest
`workspace.json` or `workspace.jsonc` starting at the source directory.
If neither exists, manual registration remains available. Set
`SHUTTLE_AUTO_WORKSPACE=ON` to require a manifest, as the CLI and preload
helper do by default. An explicit `SHUTTLE_WORKSPACE` takes precedence.
The CLI and preload helper store this setting in the build tree. Run
`cmake -USHUTTLE_AUTO_WORKSPACE build` to make the manifest optional again.

If an enclosing project already has a provider, put the installation prefix on
`CMAKE_PREFIX_PATH` and use the explicit API after `project()`.

```cmake
find_package(Shuttle 0.6 CONFIG REQUIRED)
shuttle_register_source(codec libraries/codec example::codec VERSION 1.0)
shuttle_find_package(codec 1 REQUIRED)
```

The installed SDK accepts a minimum version within the same major and minor
series. For example, `0.6.3` accepts 0.6.4 and excludes 0.6.2 and 0.7.0.
CMake uses the numeric project version, so a CLI build labeled `0.6.4-dev`
matches `0.6.4 EXACT`. Omit the version to accept any Shuttle installation.

`shuttle_find_package()` prepares a redirect for the requested name and calls
`find_package()`.
The enclosing provider keeps control and can satisfy the call itself.
The explicit helper uses source selection. Installed-first probing is available
through Shuttle's provider hook. Including `Shuttle.cmake` directly exposes the
same helpers without registering a provider.

## Register packages

For manual loading, use `shuttle_load_workspace()` to find the nearest `workspace.json` or
`workspace.jsonc` in the current source directory or its ancestors. Keep only
one of these files per directory. Alternatively pass a directory to the function
or set `-DSHUTTLE_WORKSPACE=/absolute/workspace/root` to load it at bootstrap.
A nested package can serve as the configure entry. Define its public target
before requesting it from the same build. Each manifest loads once per configure.

Use [JSONC](docs/Schemas.md#json-with-comments) for `//` and `/* ... */` comments
in workspaces, included manifests and registries. Omit trailing commas.

### Workspace schema 2

Point your editor at the [JSON Schemas](schemas/). Shuttle treats
`$schema` as an optional editor hint. The number in `schema_version`
selects the loader. Keep the schema files together for relative references.

```json
{
  "$schema": "./tools/shuttle/schemas/workspace-v2.schema.json",
  "schema_version": 2,
  "dependencies": {
    "codec": {
      "target": "demo::codec",
      "components": {"core": "demo::codec::core"},
      "candidates": [
        {"kind": "local", "path": "libs/codec", "version": "1.0"},
        {"kind": "installed"}
      ]
    }
  }
}
```

The package owns the target and component names. Source candidates can
share a version. The installed marker enables a native config probe before
building the selected source. Candidate options apply when building that
source. See the [schema and migration guide](docs/Schemas.md)
for ordering, restrictions and a working example. Existing v1 workspaces
remain supported.

Use [candidate conditions](docs/Schemas.md#conditional-candidates) to filter
sources and installed probes before solving. The
[conditional candidates example](example/conditional_candidates/) uses
`CMAKE_CXX_STANDARD` to select Catch2 v2 for C++11 and v3 for C++14 and later.

Use [CMake plugins](docs/Plugins.md) to query additional registries or delegate
a batch of packages to a backend. Install and activate Conan or vcpkg for a
workspace with `shuttle plugin use`. Use `shuttle plugin install` to download
an exact release ahead of time or `--plugin` for a one-off selection. Use
`-DSHUTTLE_PLUGINS=/absolute/path/to/module.cmake` to load a trusted local
module directly.

### Workspace schema 1

```json
{
  "schema_version": 1,
  "packages": {
    "codec": {
      "path": "libraries/codec",
      "target": "example::codec",
      "version": "1.0",
      "aliases": ["CodecLegacy"],
      "components": ["core=example::codec::core"]
    }
  },
  "dependencies": {
    "format": {
      "source": {
        "kind": "git",
        "repository": "https://example.org/format.git",
        "revision": "<40 hexadecimal commit characters>"
      }
    }
  }
}
```

Replace the illustrative repository and revision with actual pinned inputs.
`packages` and `dependencies` are optional maps keyed by the public package name.
Add [candidate collections](docs/Candidates.md) to choose among versions
or [registry imports](docs/Registries.md) to share collections across workspaces.
Use an optional `includes` array to import additional schema 1 files.
A package can declare dependency edges in `requires`.
Each local package has a `path`. Each dependency has one `source` object.

| Source kind | Required fields |
| --- | --- |
| `git` | `repository` and exactly one of `revision`, `tag`, `branch` |
| `archive` | `url`, `sha256` |
| `header` | `url`, `sha256`, `header` (relative include path) |

Use a full 40-digit commit hash for `revision` and a 64-digit hexadecimal
digest for `sha256`. For [Git tags and branches](docs/Acquisition.md#git-tags-and-branches),
run `shuttle lock` and commit `workspace.lock.json` for reproducible CI builds.
Use absolute URLs or absolute Git repository paths. Local package paths and
patch paths are relative to the manifest. Other fields are optional.

| Field | Meaning |
| --- | --- |
| `id` | Stable identity, defaults to the package name |
| `target` | Required public target, defaults to `name::name` |
| `aliases` | Array of alternate request names |
| `version` | Numeric package version string, independent of the source pin |
| `compatibility` | CMake version policy, defaults to `AnyNewerVersion` |
| `components` | Array of `component=target` mappings, default lookup uses `target::component` |
| `options` | Array of exact `NAME=value` source requirements |
| `adapter` | Name of a trusted CMake [materialization function](docs/Adapters.md), also for sources without a `CMakeLists.txt` |
| `prefer_installed` | Boolean enabling a native package probe |
| `source_subdir` | Relative source directory for non-header packages |
| `patches` | Ordered array of patch paths for acquired sources |
| `transforms` | Ordered [text replacements](docs/Acquisition.md) applied after patches |

### CMake API

The imperative form is equivalent. Register each identity once, before first use.
Git dependencies accept exactly one of `GIT_REVISION`, `GIT_TAG` or `GIT_BRANCH`.

```cmake
shuttle_register_source(codec libraries/codec example::codec
  ID example.codec VERSION 1.0 COMPATIBILITY SameMajorVersion
  ALIASES CodecLegacy COMPONENTS core=example::codec::core)

shuttle_register_dependency(format TARGET format::format
  GIT_REPOSITORY "${format_repository}" GIT_REVISION "${format_commit}"
  OPTIONS FORMAT_TESTS=OFF)

shuttle_register_dependency(parser TARGET parser::parser
  URL "${parser_url}" SHA256 "${parser_digest}"
  SOURCE_SUBDIR parser PATCHES patches/parser.patch)

shuttle_register_dependency(single TARGET single::single
  URL "${header_url}" SHA256 "${header_digest}" HEADER single/api.h)
```

Local sources and patch filenames are relative to the registering source
directory. Optional keywords mirror the manifest fields in uppercase.
`PREFER_INSTALLED` is a flag. An adapter supplied with `ADAPTER function_name`
receives the canonical package name, source directory and private binary
directory. It must create the registered target with configure-wide visibility.

Use `shuttle_require_options(format FORMAT_TESTS=OFF)` before materialization.
A repeated identical requirement succeeds. A conflicting value or a new
constraint on an existing selection fails. Options are ordinary variables
scoped to the adapter or source subdirectory. Upstream projects must honor them.

## Selection and failure behavior

- Unregistered names use native discovery. Managed requests support ordinary
  config lookup, minimum and exact versions, ranges, `QUIET`, `REQUIRED`,
  `COMPONENTS` and `OPTIONAL_COMPONENTS`. Avoid module-only and custom search
  signatures for managed names.
- Source versions use CMake's `write_basic_package_version_file()` policies.
  A source without version metadata only satisfies unconstrained requests.
  Missing optional components return false for the component. An incompatible
  version or missing required component rejects that request. Later requests
  reuse the same selection and evaluate their own requirements.
- By default Shuttle uses the registered source. With `PREFER_INSTALLED` it first
  probes a native config with the requested version and components. Installed
  targets are promoted to global visibility. Subsequent lookups reuse the
  selected config. This mode requires one canonical name and no source options.
  A failed probe that creates targets in the calling directory stops configuration.
  Arbitrary package side effects cannot be rolled back.
- Set `-DSHUTTLE_SOURCE_DIR_codec=/absolute/prepared/source` before registration for a local override
  of the canonical name. It takes priority over installed discovery and skips
  acquisition and patching.

## Cache and offline builds

Set `SHUTTLE_CACHE_DIR` to an absolute shared directory to reuse pinned inputs
across independent builds. The default is `_shuttle/cache` in the build tree.
Source locations, pins, header destinations and ordered patch and transformation digests determine
the cache entry. Shuttle locks each entry, verifies and patches a staging tree,
then publishes it and copies the sources into a private build tree. Git is
needed to acquire Git sources or apply patches. Submodules are not initialized.

Set `SHUTTLE_OFFLINE=ON` to require cache hits or prepared source overrides.
The restriction covers Shuttle acquisition. Use trusted manifests, inputs,
cache directories, installed configs, plugins and adapters. Third-party code runs with
the permissions of the configuring process and can perform its own downloads.

Use [cache inventory and repair](docs/Acquisition.md) for prepared inputs.
For relocatable CMake package exports, the [binary cache](docs/BinaryCache.md)
provides explicit key, publication and restore operations.

## Development

```sh
cmake -S . -B build/test -G Ninja
cmake --build build/test
ctest --test-dir build/test --output-on-failure -j 4
```

Tests use local fixtures, Git and a C++ compiler. The CI matrix covers CMake
3.24.0, 3.28.4 and current CMake with Ninja and Unix Makefiles on Linux.
The [architecture guide](docs/Architecture.md) maps the public API and
state ownership. The [design document](docs/DESIGN.md) includes future work. This implementation
defaults to incremental selection and handles the `FIND_PACKAGE` provider method.
Optional modes validate declared graphs, verify locks, isolate host and target
builds and handle explicitly mapped FetchContent requests.
