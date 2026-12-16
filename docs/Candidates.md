# Selecting releases

Add a `candidates` object next to `packages` in a schema 1 workspace.
Each key owns one identity. Release keys are numeric CMake versions.
Each value has either a local path or a pinned source and may declare
the other package fields including requirements. Define aliases and ID
once per collection.

```json
{
  "schema_version": 1,
  "candidates": {
    "Codec": {
      "id": "demo.codec",
      "aliases": ["CodecLegacy"],
      "versions": {
        "1.9": {"path": "old"},
        "1.10": {"path": "current"}
      }
    }
  }
}
```

The workspace loader collects all included declarations before selecting.
For imperative use call `shuttle_register_candidates(name json BASE_DIR dir)`
for each collection, then `shuttle_select_candidates()` before the first lookup.
`shuttle_list_candidates(out name)` returns the available versions.

`SHUTTLE_CANDIDATE_ORDER` defaults to HIGHEST. LOWEST reverses that preference.
Set `SHUTTLE_ORDER_CALLBACK` to a CMake function taking the output variable,
canonical name and ordered list. Return a permutation in the parent scope.
An exact `SHUTTLE_PIN_<canonical-name>` bypasses reordering. Selection precedes
materialization. Later CMake requests check the committed selection.
Locks detect drift. Pass the same ordering and pins to script and configure
operations. Use a bootstrap script to define callbacks before loading a workspace.

Collections always use the selected source. Installed-first probing remains
available for single registrations outside collections. Local release locks
track the workspace-relative source path. Source contents remain under version control.
