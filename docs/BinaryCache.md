# Caching a relocatable install

Use this explicit API for an installed prefix with relocatable CMake exports.
Call the key function in equivalent producer and consumer configurations
after project() and after registering the same workspace.

```cmake
include("${shuttle}/Shuttle.cmake")
shuttle_binary_key(key NAME Demo SOURCE_ID "${revision}"
  CONFIG Debug VARIANT "linux-x64-abi1")
```

The key covers the plan, source pins, build context, common compiler flags,
configuration and caller inputs. SOURCE_ID must identify the complete build
recipe and local source revisions. Include any additional ABI, native
dependency, SDK and feature choices in VARIANT. Script mode has no compiler
introspection. Use a key from the configured producer for publication.

```cmake
# After cmake --install, in a separate CMake script
shuttle_publish_binary(digest CACHE "${cache}" KEY "${key}" PREFIX "${install}")
```

Pass the returned tree digest through a trusted channel to the consumer.

```cmake
shuttle_restore_binary(CACHE "${cache}" KEY "${key}"
  PREFIX "${fresh}" SHA256 "${digest}")
find_package(Demo CONFIG REQUIRED PATHS "${fresh}" NO_DEFAULT_PATH)
target_link_libraries(client PRIVATE Demo::demo)
```

Use disjoint absolute paths without parent traversal and a fresh destination. The cache stores
uncompressed installed trees. Publication is immutable per key. Restoring
checks the manifest, key and file contents before and after copying.
Omitting SHA256 trusts the cache writer. Digests cover file bytes and
relative filenames and sibling symlink text. Permissions and empty directories
are outside this contract. Only use trusted installed trees and configs.
The cache does not rewrite exports or change the provider's selection.
Use a clean consumer without a competing registration or cached Demo_DIR.
See test/binary for a complete build, install, relocation and execution.
