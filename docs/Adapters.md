# Source adapters

Register a trusted function with `ADAPTER` in CMake or `adapter` in a manifest.
Shuttle calls the function with the canonical name, prepared source directory
and private binary directory. Define the function before the first request.
The adapter takes responsibility for materializing the source exactly once.

Translate option requirements into upstream variables inside the function.
Use ordinary build targets or global imported targets. Create a stable alias
for the registered public target. Map components to targets using `COMPONENTS`
or expose `public_target::component`. Unavailable targets fail only the
requests that require them. Installed configs own their own component checks.

See the [diamond fixture](../test/common/options/CMakeLists.txt) for a package whose
upstream target and option names differ from the workspace names.

## Sources without a CMakeLists.txt

An adapter can define the targets itself, so the source needs no
`CMakeLists.txt`. Name the function in `workspace.json`:

```json
{
  "schema_version": 2,
  "dependencies": {
    "tiny": {
      "candidates": [
        {
          "kind": "git",
          "repository": "https://example.org/tiny.git",
          "revision": "<40 hexadecimal commit characters>",
          "adapter": "tiny_adapter"
        }
      ]
    }
  }
}
```

Define it in the project before the first `find_package(tiny)`:

```cmake
function(tiny_adapter name source binary)
  add_library(tiny INTERFACE)
  add_library(tiny::tiny ALIAS tiny)
  target_include_directories(tiny INTERFACE "${source}/include")
endfunction()

find_package(tiny REQUIRED)
target_link_libraries(app PRIVATE tiny::tiny)
```

For a library with source files, list them with the `${source}` prefix.
Relative paths refer to the directory that calls `find_package()`.

```cmake
function(tiny_adapter name source binary)
  add_library(tiny STATIC "${source}/src/tiny.cpp")
  add_library(tiny::tiny ALIAS tiny)
  target_include_directories(tiny PUBLIC "${source}/include")
endfunction()
```

`source` includes `source_subdir` when it is set. Archives keep their
top-level directory, so set `source_subdir` to its name, for example
`tiny-1.0`. A single header needs no adapter: use the `header` source kind.
