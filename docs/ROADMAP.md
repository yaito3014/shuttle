# Shuttle roadmap

M1–M6 established the provider, workspace manifests, pinned acquisition,
installed-package discovery, package exports and distribution. The baseline
is commit `1258d34`. See the [usage guide](../README.md) for current behavior
and the [design](DESIGN.md) for architectural invariants.

Each outer milestone delivers a workflow a consumer can exercise end to end.
Each numbered step is a reviewable change with its own test or demonstration.
Keep the CMake 3.24 baseline and schema 1 behavior covered throughout. Where a
new integration needs a newer CMake, isolate that requirement to the integration.
Milestone completion does not require a release or tag.

## Implementation evidence

| Milestone | Main checks |
| --- | --- |
| M7 | Request matrix, native probes, redirect collisions and traced diamond fixtures |
| M8 | Root, nested and embedded builds, incremental generation and isolated static and shared relocation |
| M9 | Cache workers, patch drift, mirror and corruption checks, bundle import with no original sources |
| M10 | Plan validation, strict and dynamic edges, reversed traversal, installed prefix and input drift |
| M11 | Host generator, AArch64 object check, context replay and mixed discovery order |
| M12 | Offline upstream inputs, upgrade from the baseline commit, benchmark and distribution rehearsal |

See the [adoption guide](Adoption.md) for the verified Linux matrix and the
platform jobs that still need native runner results. See the
[benchmark](../benchmark/README.md) for the measurement procedure and budgets.

## M7 — Explain and validate every resolution decision

**Outcome** A developer can tell who requested a package, why Shuttle selected
it and what prevented a later request from succeeding.

| Step | Deliverable and evidence |
| --- | --- |
| 7.1 | Capture current behavior in a request matrix. Exercise provider, explicit helper and unmanaged discovery with the same inputs. Record intentional differences, including installed-first probing. |
| 7.2 | Separate request records, candidates, selections and results. Distinguish unmanaged, unsupported, unavailable and conflicting requests. Verify a failed component lookup leaves a reusable selection. |
| 7.3 | Centralize origin policy and record the first requester, canonical identity, effective options and dependency chain. Preserve the current source default and explicit installed preference. Test overrides and conflicting constraints in both request orders. |
| 7.4 | Harden redirects and native probes. Cover nested lookups, conflicting redirects, stale package directories, repeated configuration and failed configs that create targets. Demonstrate that a managed failure cannot escape to a competing prefix. |
| 7.5 | Add opt-in structured events and a human-readable explanation for each decision. Test alias attribution, rejected candidates, cache hits and failures. Exclude credentials and keep quiet lookups quiet. |

**Exit test** Run a diamond dependency in both orders. The report identifies
the first selection and both requesters, explains a deliberate conflict and
shows a single materialization on the successful path.

## M8 — Build a multi-package workspace from any entry point

**Depends on** M7. Use one evolving integration fixture for the remaining
milestones so new features have to work together.

| Step | Deliverable and evidence |
| --- | --- |
| 8.1 | Create a workspace with two libraries, a shared dependency, a generator and an application. Exercise root, nested and embedded builds with no Git metadata. |
| 8.2 | Add package-local dependency declarations with paths relative to the declaring manifest. Specify workspace defaults, aliases, duplicate declarations and parent overrides. Report both file locations on conflict. |
| 8.3 | Define the adapter contract for nonstandard upstream targets, component checks and option translation. Demonstrate a package whose upstream target names differ from its public targets. |
| 8.4 | Give shared generated headers one interface owner and one producer. Verify parallel builds, no-op rebuilds, regeneration after an input change and installation through header file sets. |
| 8.5 | Exercise static and shared exports, including a private dependency required at final static link. Resolve exported dependencies through native package configs and check required and optional components after installation. |
| 8.6 | Stage a disposable producer checkout, install it, move the prefix and make the original checkout and build tree unavailable. Build and run an independent consumer without Shuttle. |

**Exit test** The same application builds from all three entry points and
against the relocated install. Both linkage modes pass. The enclosing project
retains its provider, install prefix and build preferences.

## M9 — Reproduce source inputs and deliver offline bundles

**Depends on** M7 for source records and M8.2 for manifest ownership. Cache
maintenance can proceed alongside the later M8 steps.

| Step | Deliverable and evidence |
| --- | --- |
| 9.1 | Specify a deterministic source lock format. Record canonical locations, immutable revisions or checksums, ordered patch digests and transformation metadata. Define how local packages and developer overrides are reported. |
| 9.2 | Provide explicit create, update and verify operations through CMake. A no-op update produces byte-identical output. A normal configure never writes the lock. Locked mode reports missing and stale entries. |
| 9.3 | Separate source preparation from target creation. Prefetch locked inputs without running package build scripts. Verify the result in a fresh build with acquisition disabled. |
| 9.4 | Add cache verification, read-only consumption and mirror support. Test a corrupt completed entry, an interrupted writer, concurrent readers and a missing entry in offline mode. |
| 9.5 | Export and import a bundle containing the pinned provider, workspace inputs, patches, source lock and prepared sources. Verify integrity before use and exclude machine-specific build output. |
| 9.6 | Run the bundle in a clean environment with networking disabled, an empty user cache and no original checkout. Exercise both root and standalone entry points. |

**Exit test** A second environment can build the workspace from the bundle.
Changing one patch invalidates its entry and identifies the reason. This
milestone guarantees source inputs only. Installed selections can still vary.

## M10 — Resolve declared dependency graphs before materialization

**Depends on** M7–M9. Start with declared constraints and one candidate per
identity. Use observed cases to decide whether candidate search is necessary.

| Step | Deliverable and evidence |
| --- | --- |
| 10.1 | Build a graph from package declarations. Record edges, constraints and provenance. Display a plan without downloading sources or calling `add_subdirectory()`. |
| 10.2 | Check cycles, incompatible versions and contradictory configuration requirements before creating targets. Produce a diagnostic with paths from the entry point to both conflicting demands. |
| 10.3 | Add opt-in planned resolution alongside incremental resolution. Reuse the same validation and materialization logic. Define how dependencies discovered only during CMake execution are handled in permissive and strict modes. |
| 10.4 | Specify a resolution lock that references source identities and records selected versions, origins, options, contexts and dependency edges. Require verifiable installed-package identities or exclude those packages from strict replay. |
| 10.5 | Add explicit graph updates, a reviewable selection diff and strict replay. Test reversed traversal, a changed installed prefix, an undeclared dependency and a stale source lock. |

**Exit test** Two clean builds of the declared graph produce equivalent plans
regardless of traversal order. Strict replay either reproduces those selections
or explains the first divergence. Incremental mode remains available for
dynamic projects.

## M11 — Support native integrations and cross-compilation

**Depends on** M7 and M8 for the integration work. Context-aware lock replay
also depends on M10. Keep each integration independently selectable.

| Step | Deliverable and evidence |
| --- | --- |
| 11.1 | Introduce explicit host and target contexts. Verify that one source identity can back two isolated build directories, option sets and toolchains. |
| 11.2 | Build a host generator in an independent native build and expose it through an imported executable target. Cross-compile the consumer and verify that only the host executable runs during the build. |
| 11.3 | Generalize the independent build into an external materializer with explicit byproducts, build ordering and exported interfaces. Verify clean, incremental and parallel builds. |
| 11.4 | Add opt-in handling of a documented subset of direct FetchContent requests. Map declared names to package identities and exercise mixed `find_package()` and FetchContent requests in both orders. Preserve parent ownership and document unsupported forms. |
| 11.5 | Replay host and target selections offline. Deliberately change one toolchain and confirm the diagnostic identifies the affected context. |

**Exit test** A native generator produces a header for a cross-compiled library
from the offline workspace. The two contexts share prepared sources, use
separate build outputs and retain distinct dependency records.

## M12 — Validate adoption across platforms and at scale

**Depends on** M8 for native consumers, M9 for distribution and M11 for the
cross-compilation lane. Platform testing can start as soon as M8 is usable.

| Step | Deliverable and evidence |
| --- | --- |
| 12.1 | Extend CI to Windows and macOS, a multi-config generator and multiple compiler families. Check symbol visibility, runtime libraries, paths with spaces and configuration-specific exports. |
| 12.2 | Exercise representative pinned upstream projects through local test inputs. Include a header-only dependency, a compiled library with transitive exports and an adapter-driven dependency. Keep the normal suite offline. |
| 12.3 | Measure clean and warm configuration, repeated lookup cost, private source-copy size and concurrent cache use on a generated large workspace. Publish a reproducible benchmark and establish regression budgets from measurements. |
| 12.4 | Test provider upgrades with existing manifests, lockfiles and consuming projects. Document compatibility, migration, local overrides and recovery from stale cache entries. |
| 12.5 | Run an end-to-end distribution rehearsal from an archive in a clean environment. Publish the tested support matrix and known limitations with the adoption guide. |

**Exit test** A new consumer can adopt Shuttle using the guide, build offline,
move its installed packages and upgrade the provider with reproducible results
on the documented platforms.

## M13 — Architectural review and correctness

The [architecture guide](Architecture.md) records the public entry points,
state ownership and remaining limits.

| Step | Change | Regression coverage |
| --- | --- | --- |
| 13.1 | Preserve override provenance across function and directory scopes | Scoped overrides, late variables, source locks |
| 13.2 | Separate plan inspection from applying option requirements | Repeated inspection in incremental, planned and strict builds |
| 13.3 | Scope component requirements to their declaring dependency edge | Alias requests, native probes, repeated native lookup |
| 13.4 | Consolidate module loading and JSON validation | Malformed names, arrays, versions and exact requests |
| 13.5 | Isolate option values and use the effective source subdirectory | Conflicting variable names, root and nested entry points |
| 13.6 | Preserve field types during lock comparison | Quoted and numeric schema values |
| 13.7 | Review public API boundaries and compatibility | Linux compiler and generator matrix, offline distribution, scale benchmark |

## Pure CMake completion milestones

The acceptance boundary is a full workflow using CMake 3.24 or newer, native
build tools and an optional Git backend. The core workflow must run without
Python, a shell helper, Git, or a separately compiled resolver. Each step
below has its own change and regression coverage. Review each milestone's
combined diff independently before proceeding.

| Milestone | Steps | Exit test |
| --- | --- | --- |
| M14 — Candidate selection | Model collections, order versions, bind selected registrations, support policy callbacks, verify graph and lock integration | Inspect and configure alternate releases without executing rejected sources |
| M15 — Solver | Share compatibility rules, propagate constraints, backtrack, diagnose conflicts, bound search | Resolve an incompatible first choice and reject unsatisfiable graphs before materialization |
| M16 — Acquisition | Support alternate locators, declarative transformations, content verification, offline cache inventory and recovery | Apply a pinned transformation and rebuild without the origin or Git |
| M17 — Binary cache | Derive artifact identity, publish installed trees, verify and restore, expose native configs, test relocation | A clean consumer runs from a verified cache with mismatched variants rejected |
| M18 — Registries | Load local and pinned remote indexes, select imports, integrate prefix discovery, support offline use | Consume catalog metadata through native and provider entry points |
| M19 — Hardening | Validate inputs, harden cache and archive handling, explain failures, benchmark and set regression limits | Corrupt or incompatible inputs fail predictably, measured workloads stay within budgets |
| M20 — Completion | Stabilize APIs, document migration, run a tool-isolated workflow, rehearse distribution, verify compatibility | Resolve, prepare, publish and reuse dependencies with the pure CMake path |

An outer milestone is complete after its review findings have been assessed
and its compatibility tests pass. Remote services and alternate native
implementations remain optional future integrations.

## Completion checks

- M14 and M15 use the candidates and solver fixtures, including mixed
  incremental workspaces, option conflicts, cycles and search limits.
- M16 through M18 use acquisition, binary, catalog and bundle fixtures.
  The binary test executes a compiled consumer from a relocated install.
- M19 uses hardening fixtures and two [scale budgets](../benchmark/README.md).
- M20 runs `cmake -P example/pure_cmake/Run.cmake` from the checkout
  and the relocated distribution. The script exercises a fresh consumer
  using only CMake and local inputs. Linux CI also checks offline workflows
  inside a separate network namespace.

## M21 — JSON Schemas and unified dependencies

1. Ship v1 schemas for workspaces, registries and both locks.
2. Normalize v2 source arrays and component maps into existing registrations.
3. Resolve multiple sources for a release with configurable ordering.
4. Check valid and invalid documents in CMake and with a draft validator.
5. Demonstrate both formats with the same C++ application and document migration.
