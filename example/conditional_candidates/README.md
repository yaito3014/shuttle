# Conditional candidates by C++ standard

This example uses `CMAKE_CXX_STANDARD` to select Catch2 v2 when the standard
is unset or below 14 and v3 otherwise.

Copy [workspace.json](workspace.json) and [catch2-v2-new.patch](catch2-v2-new.patch)
to the root of a checkout of
[Cats](https://github.com/yaito3014/cats/tree/06a930214ef77affbaa5289b3adac975bc80489a).
Run these commands there using Shuttle from this revision and Git.

```sh
shuttle configure -B build/11 -G Ninja -DCMAKE_CXX_STANDARD=11
cmake --build build/11
ctest --test-dir build/11 --output-on-failure

shuttle configure -B build/20 -G Ninja -DCMAKE_CXX_STANDARD=20
cmake --build build/20
ctest --test-dir build/20 --output-on-failure
```

The manifest matches the test project's version policy without a manual pin.
Use `shuttle plan -DCMAKE_CXX_STANDARD=11 --log-level=DEBUG` to check
the selection without downloading Catch2.

The v2 options enable the compiled test main. The patch includes
`<new>` for `std::nothrow` in Catch2 v2 so the C++11 build also works
with libc++. Shuttle applies it only to the v2 source.
