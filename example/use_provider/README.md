# Codec example

Run from the Shuttle checkout root.

```sh
cmake -S example/use_provider -B build/example -G Ninja \
  -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES="$PWD/cmake/ShuttleProvider.cmake" \
  -DBUILD_SHARED_LIBS=ON
cmake --build build/example
cmake --install build/example --prefix "$PWD/build/install"
cmake -S example/use_provider/app -B build/consumer -G Ninja \
  -DCMAKE_PREFIX_PATH="$PWD/build/install"
cmake --build build/consumer
ctest --test-dir build/consumer --output-on-failure
```

The first build reads `workspace.json` and builds the library from source.
The second uses the installed package without a provider. Both use the same
component names, nested targets and generated version header. Use a separate
build tree with `BUILD_SHARED_LIBS=OFF` for a static library.
