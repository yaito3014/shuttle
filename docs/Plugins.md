# CMake plugins

Shuttle accepts two kinds of explicitly registered plugins. A **registry**
returns a catalog of alternatives for the normal solver. A **backend**
resolves an entire batch of selected packages and later creates their
CMake targets. A [source adapter](Adapters.md) is still the simplest way
to build a single source tree that Shuttle can already prepare.

Shuttle remains the CMake dependency provider. The
[Conan](https://github.com/yaito3014/shuttle-conan) and
[vcpkg](https://github.com/yaito3014/shuttle-vcpkg) backends ship separately.
The checkout includes offline test doubles under `test/plugins`.

## Installing and selecting a backend with the CLI

Run `shuttle plugin list --available` to see the built-in shortcuts and
their repositories. The catalog is bundled with Shuttle and works offline.
Run `shuttle plugin list` to see the releases installed on this machine. In a
workspace, `(used)` marks the releases selected with `plugin use`.

Use `plugin install` to download an exact release of a built-in shortcut
ahead of time. Git must be on PATH for downloads.

```sh
shuttle plugin install conan@v0.1.1
shuttle plugin install vcpkg@v0.1.0
shuttle plugin list
```

Shuttle saves a snapshot of the resolved Git commit. Listing shows the
installed versions and their full commit IDs. Reinstalling the same version
keeps the original commit even if the remote tag has moved. Installing and
listing do not run plugin code.

From a workspace that uses the Conan backend, run `plugin use` to install
the requested release if needed and activate it for that workspace.

```sh
shuttle plugin use conan@latest
shuttle configure -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
shuttle plan -DCMAKE_BUILD_TYPE=Release
```

Use an exact tag such as `conan@v0.1.1` to choose a specific release.
`@latest` checks the upstream repository for the highest stable
`vMAJOR.MINOR.PATCH` tag and prints the selected tag and commit.

The selection applies to the nearest workspace, including commands run
from its subdirectories. Shuttle records the approved commit in local
state keyed to the workspace's resolved path. A checkout at a different path
needs its own activation. Configure and workspace commands reuse the saved
commit until you run `plugin use` again.

Run `shuttle plugin unuse conan` to clear the selection for the current
workspace. The release stays installed for other workspaces. Explicit
`--plugin` and `SHUTTLE_PLUGINS` settings still apply.

Use `--plugin NAME@TAG` on a configure or workspace command to try an
installed release for that invocation. It takes precedence over the saved
selection for that backend. Repeat the flag to
select several backends. CMake reuses explicit selections during
regeneration. Run `shuttle configure` again to return to the workspace's
saved selections. Activating a plugin grants its CMake code the
permissions of the caller.

The store defaults to `$XDG_DATA_HOME/shuttle/plugins` or
`~/.local/share/shuttle/plugins` on Unix and
`%LOCALAPPDATA%/Shuttle/plugins` on Windows. Set the
`SHUTTLE_PLUGIN_DIR` environment variable to an absolute path to override
the store. Saved selections live in the store's `workspaces` directory,
outside the checkout.

## Loading trusted local modules

Set `SHUTTLE_PLUGINS` to a CMake list of absolute paths to trusted local
CMake files. A single module may register several plugins. For example,
run the following from a Shuttle checkout with the helper on PATH.

```sh
plugin="$PWD/test/plugins/Fixture.cmake"
shuttle plan "-DSHUTTLE_PLUGINS=$plugin" "-DSHUTTLE_WORKSPACE=$PWD/test/plugins"
shuttle configure -S test/plugins -B build/plugins "-DSHUTTLE_PLUGINS=$plugin"
```

The helper passes the setting to CMake. Configure remembers it in the build
cache. Supply it again to each script command. Shuttle includes these modules
before reading the workspace. For manual use, include `Shuttle.cmake` with
automatic loading disabled and `SHUTTLE_WORKSPACE` unset, register callbacks,
then call `shuttle_load_workspace()`.

Modules execute trusted CMake code with the caller's permissions. Manifest
and registry entries can select a registered name, but cannot load a plugin
file or specify a plugin callback. Validate all plugin-specific data before
using it. Keep credentials out of settings, requests, graphs and diagnostics.
Use functions for callbacks. Configuration local to the loading function
goes out of scope after registration.

## Registration and callback conventions

```cmake
shuttle_register_registry_plugin(
  NAME fixture API_VERSION 1
  QUERY fixture_query
  SUPPORTS_OFFLINE SUPPORTS_READ_ONLY
)

shuttle_register_backend(
  NAME dummy API_VERSION 1
  RESOLVE dummy_resolve
  VERIFY dummy_verify
  MATERIALIZE dummy_materialize
  PREFETCH dummy_prefetch
  SUPPORTS_OFFLINE SUPPORTS_READ_ONLY
)
```

Names are case-sensitive, start with an ASCII letter and may contain ASCII
letters, digits, underscores and hyphens. Register each name once per kind.
Define all callback commands before registration. API version 1 requires
`QUERY` for registries and `RESOLVE`, `VERIFY` and `MATERIALIZE` for backends.
`PREFETCH` and both capability flags are optional.

Each callback takes an output variable name first. Return a JSON object
with `set(${out} "${document}" PARENT_SCOPE)` for query and resolution.
For other callbacks return `set(${out} TRUE PARENT_SCOPE)` only on success.
Use `message(FATAL_ERROR ...)` for actionable failures. A failed callback
stops the operation. Shuttle never retries a different candidate after
delegation.

The final argument is a JSON object containing `api_version`, `name`,
`offline` and `read_only`. Backend contexts also contain `settings`. If a
manifest declares those settings, `settings_directory` is the absolute path
of its directory. Resolve relative paths in settings against it. Keep it
out of the returned graph, whose fingerprint has to match across checkouts.
Offline forbids network access. Read-only forbids cache writes. Shuttle
checks plugin support before dispatch and preserves these restrictions
across package-local option scopes. The plugin is responsible for enforcing
them in any external tools it invokes.

## Registry query

```json
{
  "schema_version": 2,
  "registries": {
    "index": {
      "plugin": "fixture",
      "packages": ["Alpha"],
      "settings": {"channel": "stable"}
    }
  }
}
```

`QUERY(out packages settings context)` receives a CMake list of package
names (empty means all), a JSON settings object (default `{}`), and the
context. Return a [v2 registry](../schemas/registry-v2.schema.json).
Shuttle validates the selected entries and applies the usual conditions,
version ordering, pins and graph constraints. Relative paths use the
importing manifest's directory. Translate remote metadata into pinned
sources and reject untrusted local paths and executable adapter names.

The imperative equivalent with empty settings is
`shuttle_import_registry(PLUGIN fixture PACKAGES Alpha)` followed by
`shuttle_select_candidates()`. Relative paths then use
`CMAKE_CURRENT_SOURCE_DIR`. A registry callback should limit work to
metadata discovery. It must work in CMake script mode.

## Delegating selected candidates

```json
{
  "schema_version": 2,
  "backends": {"dummy": {"profile": "debug;test"}},
  "registries": {
    "index": {"plugin": "fixture", "packages": ["Alpha"], "settings": {"channel": "stable"}}
  },
  "dependencies": {
    "Beta": {
      "id": "beta-id",
      "target": "test::beta",
      "requires": {"Alpha": {"version": "1.0"}},
      "candidates": [
        {"kind": "backend", "backend": "dummy", "version": "2.0", "request": {"reference": "b;2"}}
      ]
    }
  }
}
```

Declare settings at most once per backend across the workspace. Each
backend candidate has a required JSON `request` object interpreted by its
plugin. It can also declare `version`, `requires` and `when`. Declare the
actual numeric version if consumers use versioned requests. The backend
must enforce that version when resolving the request.

1. Shuttle solves candidate selection before calling any backend. A backend
   can compete with native sources. Only selected backend candidates enter a
   batch. Collect all requests for a given backend in one selection pass.
2. `RESOLVE(out requests context)` runs once per selected backend. The
   `requests` JSON object maps Shuttle package IDs to records with `name`,
   `target`, `request` and any declared metadata such as `version` and
   `requires`. Component mappings use the internal `component=target` array
   form. Resolve metadata only, without installing packages or defining targets.
3. Return a deterministic JSON object with a `packages` map covering every
   requested ID and all externally owned transitive IDs. Each value is a
   nonempty, semicolon-free string identifying the exact external build.
   Include revision, ABI and other relevant inputs in these identities.
   Additional JSON fields are passed through to later callbacks.

   ```json
   {"packages":{"Alpha":"a/1","beta-id":"b/2","Transitive":"lib/1"}}
   ```

   Use consistent IDs across plugins. Shuttle rejects overlapping ownership
   by ID. It cannot infer that two differently named packages are equivalent.
4. `MATERIALIZE(out requests graph context)` runs on the first compatible
   request for any package in the batch. Provide every requested public
   target, using globally visible targets for cross-directory consumption.
   Subsequent requests reuse the batch. The usual package version and
   component checks still apply.

### Verification and limits

- `VERIFY(out requests graph context)` checks the resolved graph during
  lock verification, offline or read-only configuration and read-only cache
  verification. In read-only mode also check that the required artifacts
  are available. This callback must work without CMake targets.
- `PREFETCH(out requests graph context)` prepares the batch for prefetch
  and cache repair, without creating targets. These commands fail if the
  callback is missing. Cache status reports `EXTERNAL` for backend packages.
- Source locks record a catalog fingerprint for registry results. For a
  backend, `location` names the plugin, `digest` fingerprints the batch
  requests and settings, and `pin` fingerprints the complete returned
  graph. Resolution locks and binary keys include these inputs. Replay
  recomputes and compares fingerprints before materialization. Keep any
  external lockfiles needed to reproduce the graph under version control.
- Backend packages have no Shuttle-managed source directory. Source
  overrides, source options, mapped FetchContent, external source builds
  and simultaneous installed probes are unsupported for these packages.
  Bundling workspaces that use either plugin type is unsupported.
- During automatic workspace loading, resolution runs before language
  initialization. Supply stable inputs explicitly in settings. Keep
  target creation and compiler-dependent build steps in materialization.
