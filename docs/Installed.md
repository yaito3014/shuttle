# Using an installed Shuttle

Shuttle requires CMake 3.24 or newer. Replace `/path/to/prefix` below with
the Shuttle installation prefix. To use the CLI, add that prefix's `bin`
directory to `PATH`. On Windows, run `shuttle.cmd` in Command Prompt or
`shuttle.ps1` in PowerShell. Run `shuttle --version` from any directory to
print the installed Shuttle version.

## Create a workspace

Run `shuttle init` from the root of your CMake project. For an SDK-only
installation, run the same command through CMake.

```sh
cmake -P "/path/to/prefix/share/Shuttle/shuttle.cmake" -- init
```

If the project already has `workspace.json` or `workspace.jsonc`, use that
manifest. Declare dependencies there using the package names from your
`find_package()` calls. The SDK includes JSON Schemas under
`share/Shuttle/schemas`.

## Configure with the CLI

```sh
shuttle configure -B build
cmake --build build
```

Run `shuttle --help` for commands to plan, lock, and prepare dependencies.

For a workspace that uses the Conan backend, run
`shuttle plugin install conan@v0.1.1` and activate it from the workspace
with `shuttle plugin use conan@v0.1.1`. Use `--plugin conan@v0.1.1` for a
one-off selection. The vcpkg shortcut works the same way with
`vcpkg@v0.1.0`. Git is required for installation. `shuttle plugin list`
shows the installed versions and their pinned commits.

## Configure with the SDK

```sh
cmake -C "/path/to/prefix/share/Shuttle/shuttle.cmake" -S . -B build
cmake --build build
```

Both configure commands enable the provider and discover the nearest
workspace manifest from the configured source directory.
