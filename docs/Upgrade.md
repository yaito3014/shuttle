# Upgrading Shuttle

1. Keep a copy of the previous provider directory. Replace the full module tree,
   including the templates. Set `CMAKE_PROJECT_TOP_LEVEL_INCLUDES` to the new
   absolute path and reconfigure the existing build.
2. Schema 1 registrations and incremental discovery remain the defaults.
   Enable manifest imports, planning, source locks and mapped FetchContent
   individually. A repository moving to strict resolution should inspect the
   trace in planned mode first and declare its missing edges.
3. Verify existing source locks with `VERIFY`. Run `DIFF` for an existing graph
   lock before an explicit update. Review changes to inputs, options, tools
   and selected origins. Normal configuration leaves lockfiles unchanged.
4. For local development, point `SHUTTLE_SOURCE_DIR_<name>` at a prepared tree.
   Source locks require explicit `SHUTTLE_ALLOW_OVERRIDES=ON` for this.
   Resolution locks require canonical inputs. Keep developer builds separate.
5. Use `VERIFY_CACHE` to check prepared data. Old entries without a tree
   checksum can be read in ordinary mode. Run `PREFETCH` with
   `SHUTTLE_VERIFY_CACHE=ON` on a writable cache with the inputs available to
   repopulate incomplete or corrupt entries. Use a fresh private build tree
   if a project modified its private copies.

The upgrade test extracts the original provider and example from commit
`1258d34`, rebuilds the same consumer with the new provider and checks a
frozen schema 1 source lock. Archive-only distributions skip the history test.
