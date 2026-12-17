# Codec example

Run from the Shuttle checkout root.

```sh
cmake -C shuttle.cmake -S example/use_provider -B build/example -G Ninja \
  -DBUILD_SHARED_LIBS=ON
cmake --build build/example
cmake --install build/example --prefix "$PWD/build/install"
cmake -S example/use_provider/app -B build/consumer -G Ninja \
  -DCMAKE_PREFIX_PATH="$PWD/build/install"
cmake --build build/consumer
ctest --test-dir build/consumer --output-on-failure
```

The first build reads `workspace.json` and builds viewer and codec from source.
The second uses the installed packages without a provider. Both use the same
component names, nested targets and generated version header. Use a separate
build tree with `BUILD_SHARED_LIBS=OFF` for a static library.

To build the application directly from the workspace, run
`shuttle configure -S example/use_provider/app -B build/nested` with the
installed launcher or use `cmake -C shuttle.cmake` with the same arguments.
Without the hook, the standalone application uses the installed packages.
