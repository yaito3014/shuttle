# Preparing pinned sources

Set `SHUTTLE_MIRRORS` to an ordered CMake list of URL bases. Shuttle tries
`<base>/<lowercase sha256>` before the declared URL. Each download must
match the pin. The existing single `SHUTTLE_MIRROR` takes precedence and
disables fallback, including for Git. Git repositories and patches require
Git on a cold cache.

For text changes without Git, add `"transforms":["fix.json"]` beside a
dependency's source, or pass `TRANSFORMS` to shuttle_register_dependency.
Each JSON file replaces one existing regular text file after patching,
in declaration order. Use a relative path from the prepared tree, a lowercase
SHA256 of the file immediately before replacement and literal UTF-8 content.

```json
{"path":"include/api.h","sha256":"<64 hex digits>","content":"int api(void);\n"}
```

Descriptor bytes affect the lock and cache key. Keep descriptors under
the workspace for bundling. A source override must already be prepared.

Run ShuttleTool with `SHUTTLE_ACTION=CACHE_STATUS` for an offline JSON
map of package names to LOCAL, MISSING, CORRUPT or READY. Inventory does
not require a lock. VERIFY_CACHE checks the lock and all prepared trees.
REPAIR checks the lock and refetches missing or corrupt entries, respecting
read-only and offline settings. Offline use always verifies cached content.
A matching inventory detects accidental damage. Use a trusted cache and
trusted sources, since cache writers can change both files and checksums.

New source trees use a v2 integrity digest that distinguishes symlinks
from regular files. Existing unprefixed inventories remain readable with
their original verification rules. SHUTTLE_TRACE_FILE records locator
attempt numbers and cache decisions without writing download URLs.

Use portable member names. Archive paths must be relative and cannot contain
parent traversal, colons, semicolons, backslashes or square brackets.
Tree enumeration rejects square brackets, backslashes and line breaks
in member names. Cache roots can contain spaces and square brackets.
Links in staged sources and bundles must resolve inside the staged tree.
Import only trusted bundles. Integrity checking cannot sandbox package code.
