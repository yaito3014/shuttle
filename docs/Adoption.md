# Adopting Shuttle

## Command-line helper

Run `shuttle init` in the intended workspace root to create a schema v2
`workspace.json` with an empty `dependencies` object and a `$schema` entry
pointing to the [latest workspace v2 schema](https://yaito3014.github.io/shuttle/latest/workspace-v2.json).
The command takes no arguments and stops if that directory already contains
`workspace.json` or `workspace.jsonc`. Add your dependencies to the manifest
before configuring.

After [installation](../README.md#install-and-bootstrap), run these commands
from a workspace or a nested project. Use a fresh workspace for `shuttle lock`.

```sh
shuttle plan
shuttle lock
shuttle verify
shuttle prefetch
shuttle cache status
shuttle cache verify
shuttle configure -B build -G Ninja -DSHUTTLE_OFFLINE=ON
cmake --build build
```

`shuttle lock` creates the source lock at the workspace root and refuses
to overwrite it. Use `shuttle update` to refresh it after editing dependencies.
`shuttle cache repair` repairs cached sources using the lock. For a bundle,
pass `-DSHUTTLE_BUNDLE=...` and `-DSHUTTLE_BUNDLE_INPUTS=...` to `shuttle bundle`.

`configure` forwards CMake configure arguments and loads the provider through
an initial cache file. Discovery starts at the source directory, including
when using `-S`. Commands such as `plan` and `lock` accept `-DNAME=value`
options and search from the current working directory. To override discovery,
pass `-DSHUTTLE_WORKSPACE=/absolute/path`. Each command runs independently, so
pass options such as `SHUTTLE_CACHE_DIR` consistently. To enforce a source lock
at configure time, pass `-DSHUTTLE_SOURCE_LOCK=/absolute/path/to/workspace.lock.json`.
When the workspace lock contains [Git tags or branches](Acquisition.md#git-tags-and-branches),
Shuttle verifies it automatically unless you specify a different source lock.

The checkout also supports `cmake -P /path/to/shuttle.cmake -- plan` and
the other subcommands without a launcher. For a single configure process,
run `cmake -C /path/to/shuttle.cmake -S . -B build`. The helper preserves
other top-level includes. If another dependency provider already owns the
build, use the [explicit API](../README.md#install-and-bootstrap).

## Diagnostic output

Shuttle uses CMake's log levels. The default hides progress and decision
messages. Use `VERBOSE` to see the workspace root, manifests and registries,
installed package lookups, source fallbacks and lock operations.
`DEBUG` also shows each directory searched, registered targets and aliases,
candidate decisions, cache hits and misses, and download attempts by number.

To investigate a failed `find_package()`, look for the requester's source
directory and the reason Shuttle skipped or attempted an installed lookup.
The log identifies redirects, reused targets and missing component targets.
An `UNMANAGED` result means CMake handles the lookup itself.

```sh
shuttle configure -B build --log-level=VERBOSE
shuttle plan --log-level=DEBUG 2>plan.json
shuttle cache verify --log-level=DEBUG
cmake --log-level=DEBUG -C /path/to/shuttle.cmake -S . -B build
cmake --log-level=DEBUG -S . -B build \
  -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=/path/to/cmake/ShuttleProvider.cmake
```

For script commands, place the option after the command name. Progress and
decision messages go to standard output. On success, `plan` and `cache status`
still write their JSON to standard error. Local paths can appear in logs.
Use `SHUTTLE_TRACE_FILE` for a separate JSON Lines decision history.

## Running the modules directly

Run the commands below in a POSIX shell from a Shuttle checkout. They work
on a disposable copy of the example. To use an installed SDK with this
example, set `modules` to `<prefix>/share/Shuttle/cmake` instead of the
checkout's `cmake` directory.

```sh
modules="$PWD/cmake"
work="$(mktemp -d)"
cp -R example/use_provider "$work/project"
root="$work/project"

shuttle_tool() {
  cmake "-DSHUTTLE_WORKSPACE=$root" "-DSHUTTLE_CACHE_DIR=$work/cache" \
    "-DSHUTTLE_ACTION=$1" -P "$modules/ShuttleTool.cmake"
}
shuttle_tool PLAN
shuttle_tool CREATE
shuttle_tool VERIFY
shuttle_tool PREFETCH
shuttle_tool CACHE_STATUS
shuttle_tool VERIFY_CACHE
```

## Declare and inspect the graph

A workspace may include package-local manifests. Each file declares
`schema_version` 1 and resolves paths from its own directory. Shuttle loads
the parent first and each included file once. Duplicate identities and aliases
are errors. To keep an enclosing project's explicit registration for a
canonical name, set `SHUTTLE_PARENT_OVERRIDES=ON` before loading the workspace.

```json
{
  "schema_version": 1,
  "includes": ["viewer/dependencies.json"],
  "packages": {
    "codec": {"path": "codec", "target": "example::codec", "version": "1.0"}
  }
}
```

The viewer manifest puts a `requires` object on its package. The keys are
registered names or aliases. A requirement can contain `version`, `exact`,
`components` and `options`. For example,
`"requires": {"codec": {"version": "1...<2", "components": ["core"]}}`.
Use a single version for an exact requirement. Source options use
`["OPTION=value"]`. Keep actual `find_package()` calls in the consuming
CMakeLists. Planning checks declared constraints before package creation.
Target-backed components are checked when targets become available.
A declared component applies to requests from the declaring package only.
Aliases refer to the same dependency. Declare each dependency once per parent.
Use strings for versions, a JSON boolean for `exact` and arrays of nonempty
strings for option and component lists. Semicolons separate CMake list items
and are unsupported within a single manifest string value.

Call `shuttle_plan(plan)` to inspect the proposed graph without applying
its options, creating targets or changing the active resolution mode.

| SHUTTLE_RESOLUTION | Behavior |
| --- | --- |
| INCREMENTAL | Default. Resolve requests as the build encounters them. |
| PLANNED | Preflight declared sources and report additional edges in the trace. |
| STRICT | Also reject undeclared nested requests in the managed graph. |

Top-level code can request any registered package. In strict workspaces,
list intentionally unmanaged names in `SHUTTLE_NATIVE_ALLOW`. Git remains
available to the acquisition backend. A [candidate collection](Candidates.md) opts an
identity into bounded backtracking over declared constraints. Resolve all
members of the workspace before requesting targets. Dynamic find_package
calls cannot revise the selection.
In PLANNED and STRICT modes, installed lookups must satisfy both the
parent's declared version and the caller's request. Shuttle narrows the
initial probe and checks each reuse against the selected version and the
native compatibility file. If a native config creates targets before an
incompatibility becomes apparent, configuration stops because replacing
those targets with a source build would be unsafe.

## Record selections and replay them

```sh
configure_graph() {
  cmake -S "$root" -B "$work/build" -G Ninja \
    "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=$modules/ShuttleProvider.cmake" \
    "-DSHUTTLE_SOURCE_LOCK=$root/workspace.lock.json" \
    "-DSHUTTLE_GRAPH_LOCK=$work/graph.json" \
    "-DSHUTTLE_TRACE_FILE=$work/decisions.jsonl" "$@"
}
configure_graph -DSHUTTLE_GRAPH_ACTION=CREATE
configure_graph
cmake --build "$work/build"
configure_graph -DSHUTTLE_GRAPH_ACTION=DIFF
```

- **Source lock.** The script actions CREATE, UPDATE and VERIFY operate on
  `workspace.lock.json` or an explicit `SHUTTLE_SOURCE_LOCK`. The lock records
  immutable Git or download inputs, paths inside the prepared tree and ordered
  patch hashes. Workspace packages remain editable. Keep their revision in
  source control. Use public, credential-free locators. Supply authentication
  outside the manifest. A lock never contains downloaded content.
- **Resolution lock.** `SHUTTLE_GRAPH_LOCK` enables strict workspace validation.
  CREATE and UPDATE capture actual selections at the end of a configure.
  DIFF reports changed paths. These actions apply once. The next configure
  defaults to VERIFY. Changed pinned inputs fail at registration. Effective
  options, origins, contexts and edges are checked at the end of configuration.
  Verification cannot roll back code that has already run.
- **Installed packages.** The default lock policy excludes installed selections.
  `SHUTTLE_LOCK_INSTALLED=VERIFY` records the native config path, version and
  hash of its containing directory. Moving that prefix changes its identity.
  The graph lock does not authenticate external binaries. Use
  `SHUTTLE_CONTEXT_ID` to distinguish additional ABI or environment inputs.
  Treat lockfiles as project data. They can include paths and option values.

## Choose the source and explain a result

Set `SHUTTLE_ORIGIN_POLICY` to REGISTERED (the default), SOURCE or INSTALLED.
The explicit helper, source overrides, aliases and source-specific options
keep source selection. For per-package policy, name a function in
`SHUTTLE_ORIGIN_CALLBACK`. It receives an output variable, the canonical
name and the integration mode PROVIDER or EXPLICIT. Return a policy through
`PARENT_SCOPE`. For build logic see [source adapters](Adapters.md).

```cmake
function(choose_origin out name mode)
  if(name STREQUAL "codec")
    set(${out} SOURCE PARENT_SCOPE)
  else()
    set(${out} REGISTERED PARENT_SCOPE)
  endif()
endfunction()
set(SHUTTLE_ORIGIN_CALLBACK choose_origin)
```

After lookup, `shuttle_get_result(codec status reason)` returns the latest
outcome for that request name. `shuttle_get_selection(codec selected)`
provides `selected_NAME`, `selected_ID`, `selected_ORIGIN`, `selected_FIRST`,
`selected_CHAIN`, `selected_STATE`, `selected_TARGET` and `selected_OPTIONS`.
Use `shuttle_explain(codec text)` for a one-line explanation.
The optional trace appends JSON lines with requester, chain, canonical name,
first requester, origin, decision and reason. Each build should use its own
trace file. Keep secrets out of names, paths and third-party diagnostics.

## Build disconnected

PREFETCH prepares locked inputs without executing their build scripts.
A mirror specified by `SHUTTLE_MIRROR` supplies downloads at
`<base>/<sha256>` and repositories at `<base>/<commit>.git`. The original
pin remains authoritative. The default cache is writable.
`SHUTTLE_CACHE_READ_ONLY=ON` verifies prepared trees and forbids writes to
the cache. `SHUTTLE_VERIFY_CACHE=ON` enables checks and repair in writable mode.

```sh
cmake "-DSHUTTLE_WORKSPACE=$root" "-DSHUTTLE_CACHE_DIR=$work/cache" \
  -DSHUTTLE_ACTION=BUNDLE "-DSHUTTLE_BUNDLE=$work/sources.tar" \
  "-DSHUTTLE_BUNDLE_INPUTS=app;viewer;codec;CMakeLists.txt" \
  -P "$modules/ShuttleTool.cmake"
sha="$(cat "$work/sources.tar.sha256")"
cmake "-DSHUTTLE_BUNDLE=$work/sources.tar" "-DSHUTTLE_BUNDLE_SHA256=$sha" \
  "-DSHUTTLE_DESTINATION=$work/import" -P "$modules/ShuttleImport.cmake"
cd "$work/import"
cmake -S workspace -B build -G Ninja \
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=$PWD/provider/ShuttleProvider.cmake" \
  "-DSHUTTLE_CACHE_DIR=$PWD/cache" -DSHUTTLE_CACHE_READ_ONLY=ON \
  "-DSHUTTLE_SOURCE_LOCK=$PWD/workspace/workspace.lock.json" -DSHUTTLE_OFFLINE=ON
cmake --build build
cmake --install build --prefix "$PWD/prefix"
mv prefix moved
cmake -S workspace/app -B consumer -G Ninja "-DCMAKE_PREFIX_PATH=$PWD/moved"
cmake --build consumer
ctest --test-dir consumer --output-on-failure
```

The archive contains the provider, selected workspace inputs, manifests,
patches, lock and prepared sources. List only source paths inside the workspace.
Keep output directories outside the selected paths. Import into a new directory.
The example uses a locally generated checksum. For transfers obtain the digest
through a trusted channel and use a trusted importer. Provider offline mode
does not restrict arbitrary third-party processes.

## Independent builds and FetchContent

Use `shuttle_prepare_context(prefix package HOST|TARGET ...)` for context
directories and `shuttle_add_external` to build and import one installed
artifact per package and role. For example, a project building a generator
and a target library from the same source can use the following on Linux.

```cmake
shuttle_add_external(demo::generate PACKAGE Tools ROLE HOST KIND EXECUTABLE
  ARTIFACT bin/generate OPTIONS BUILD_TOOL=ON)
shuttle_add_external(demo::runtime PACKAGE Tools ROLE TARGET KIND STATIC
  ARTIFACT lib/libruntime.a INCLUDE_DIR include BYPRODUCTS include/runtime.h
  OPTIONS BUILD_TOOL=OFF)
```

External CMake builds install Release artifacts. Use relative install paths,
an explicit TOOLCHAIN if needed and IMPLIB for Windows shared libraries.
HOST defaults to the native environment or `SHUTTLE_HOST_TOOLCHAIN`. TARGET
inherits `CMAKE_TOOLCHAIN_FILE`. The context includes the toolchain file hash
and sorted options. Imported targets depend on their external build. Use
`$<TARGET_FILE:demo::generate>` in a custom command and list the executable
target in DEPENDS. The [context fixture](../test/contexts/CMakeLists.txt)
shows a full build.

Set `SHUTTLE_FETCHCONTENT=ON` before provider registration and call
`shuttle_map_content(legacy codec)` before `FetchContent_MakeAvailable(legacy)`.
The mapping explicitly substitutes the registered source for the declaration.
Only map ordinary source dependencies. Installed-only selections, custom
download, update or patch commands, alternate source subdirectories,
package overrides and special directory flags are unsupported.
Unmapped requests stay with CMake and may perform their own acquisition.
An enclosing provider retains control when using the explicit API.

## Extending a workspace

1. Move alternative releases under a single [collection](Candidates.md).
   Use PLAN to inspect the selection and lock it before acquisition.
2. Share version metadata with [registries](Registries.md). Prime remote
   indexes while online. A catalog change requires reviewing the lock.
3. Use [transforms and cache actions](Acquisition.md) to prepare inputs
   with CMake. Run REPAIR with a writable cache and available sources.
4. Publish [relocatable installs](BinaryCache.md) with a key derived from
   the selected graph and an explicit source revision and ABI variant.

The [script example](../example/pure_cmake/Run.cmake) exercises all four
steps using local files and a header-only package. The binary test also
compiles, links and runs a client after deleting the producer's build.

## Verification matrix

| Environment | Coverage |
| --- | --- |
| Linux, GCC, CMake 3.24.0, 3.28.4 and 4.5.1 | Ninja and Unix Makefiles |
| Linux, Clang, CMake 4.5.1 | Ninja Multi-Config and AArch64 bare-metal object verification when Clang and readelf are present |
| Windows with MSVC and macOS with Clang | Multi-config CI jobs. Confirm results on those runners before claiming platform support. |

Run `ctest --test-dir build -C Debug --output-on-failure` after configuring
this repository. The Linux bundle and distribution tests also passed in a network namespace
with no external interfaces. The distribution rehearsal installs Shuttle, archives the
installation, rebuilds the example from a verified offline bundle and runs a
separate consumer against a relocated prefix. See the [upgrade guide](Upgrade.md)
and [benchmark](../benchmark/README.md) for operational checks.
