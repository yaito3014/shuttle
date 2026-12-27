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
