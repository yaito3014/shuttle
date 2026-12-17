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
map of package names to LOCAL, MISSING, CORRUPT or READY. Inventory needs
a source lock to identify commits for Git tags and branches.
VERIFY_CACHE checks the lock and all prepared trees.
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

## Git tags and branches

Choose one Git selector per candidate. Use `revision` for a full 40-digit
commit hash, `tag` for a release or `branch` for a development branch.
For example, a schema 2 workspace can use a tagged Catch2 release.

```json
{
  "schema_version": 2,
  "dependencies": {
    "Catch2": {
      "candidates": [
        {
          "kind": "git",
          "repository": "https://github.com/catchorg/Catch2.git",
          "tag": "v3.7.1",
          "version": "3.7.1"
        }
      ]
    }
  }
}
```

To follow a branch, replace the `tag` field with e.g. `"branch": "devel"`.
Keep `version` consistent with the package you select. Shuttle uses that
field for version constraints and never infers a version from Git.
Schema 1 uses the same selectors inside `source`.

Use short, exact names like `v1.0` or `release/stable`. Shuttle accepts
ASCII letters, digits, `_`, `+`, `@` and internal dots, dashes and slashes,
subject to Git ref naming rules. Omit the `refs/` prefix. Wildcards and
revision expressions are unsupported. A branch and a tag can share a name.
Both lightweight and annotated tags must resolve to commits.

### Sharing a pin

```sh
shuttle plan
shuttle lock
shuttle verify
shuttle configure -B build
```

`plan` shows the requested ref without contacting the Git remote.
`lock` resolves selected refs and records their full names and commit
hashes in `workspace.lock.json`. Commit that file alongside the manifest.
`verify` checks the manifest against the recorded inputs without looking
up the current branch or tag. A cold checkout still needs access to the
locked commit. Use `shuttle prefetch` before working offline.

Run `shuttle update` to refresh refs and review the lock diff. Branches
can advance. If a tag points to a different commit, Shuttle reports both
hashes and leaves the lock unchanged. After reviewing the change, run
`shuttle update -DSHUTTLE_ACCEPT_MOVED_TAGS=ON` to accept moved tags
for that invocation. This check also applies to resolution lock updates
and floating builds.

### Configuring without a source lock

Shuttle first checks an explicit `SHUTTLE_SOURCE_LOCK`, otherwise
`workspace.lock.json` at the workspace root. If neither is present, a
resolution lock in `VERIFY` mode can provide the commits. A missing or
stale entry in the selected lock fails configuration. With no applicable
lock, `SHUTTLE_GIT_REF_POLICY` controls configure behavior.

| Policy | Behavior |
| --- | --- |
| `AUTO` | Default for local builds. Resolve each repository and ref once per build tree and reuse the commit on reconfigure. |
| `LOCKED` | Default when the `CI` environment variable is truthy. Require a source or resolution lock, even if local pins exist. |
| `FLOATING` | Resolve again on each online configure. An existing source or resolution lock in verification mode still takes precedence. |

Local pins live in `<build>/_shuttle/git-refs.json`. Configuring never
writes the workspace source lock. A live lookup uses Git to inspect the
exact ref and fetch its object with a shallow history to verify the commit.
Offline mode, a read-only cache and `SHUTTLE_MIRROR` disable live lookups.
In those modes, `AUTO` and `FLOATING` can reuse an existing local pin.
