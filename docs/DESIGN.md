# Reusable Dependency Resolution and Target-oriented CMake Builds

**Status** — Design proposal

## 1. Objectives

A consumer should be able to request a package and link its public targets without knowing where its sources reside, how it was acquired, where it was built, or which usage requirements it imposes.

The system should support:

- Configuring an entire workspace containing multiple packages.
- Configuring an individual package independently.
- Embedding a package in a parent build that controls dependency resolution.
- Consuming a relocated installation through native `find_package()`.
- Reusing compatible installed packages.
- Sharing acquired sources across independent build trees.
- Configuring offline when all necessary inputs are available.

The installed package must not depend on the provider.

The provider should be independently distributable and must not depend on the layout, namespace, or conventions of the workspace that originally adopted it.

## 2. Design principles

### 2.1. Standard consumer interfaces

Consumers should primarily use standard CMake interfaces:

```cmake
find_package(codec 1.2 CONFIG REQUIRED)
target_link_libraries(app PRIVATE example::codec)
```

Dependency acquisition and selection are concerns of the enclosing build, not of the consumer.

A package should remain usable without the provider whenever its dependencies can be satisfied through native CMake mechanisms.

### 2.2. Separation of concerns

Keep the following operations conceptually independent:

- Request interpretation.
- Candidate discovery.
- Dependency resolution.
- Source acquisition.
- Source preparation.
- Package materialization.
- Request validation.
- Publication of package interfaces.

These boundaries are architectural rather than requirements for separate processes, libraries, or plugins.

### 2.3. Stable package identity

Package identity must be independent of:

- CMake package names.
- FetchContent identifiers.
- Public target names.
- Source repositories.
- Acquisition methods.
- Selected versions.
- Build directories.

### 2.4. Immutable selection within a build graph

Once a package has been materialized, its selected version, origin, and configuration must not be silently replaced within the same build graph.

Every subsequent request must be evaluated against the existing selection.

### 2.5. Target-oriented builds

Targets own their usage requirements.

The provider must not impose global compiler flags, linkage preferences, warning policies, or project-specific build conventions.

### 2.6. Progressive implementation

Preserve architectural boundaries that permit future extensions, but implement only the capabilities required by existing use cases.

A general-purpose package registry, dependency solver, binary cache, and plugin framework are not prerequisites for the initial implementation.

## 3. Scope and guarantees

### 3.1. Required guarantees

The provider must guarantee, for managed packages:

- Consistent package identity.
- At most one materialized selection per package and resolution context within a build graph.
- Validation of every supported request.
- Detection of incompatible explicit configuration requirements.
- Detection of dependency cycles.
- Safe concurrent source acquisition.
- Separation of shared source inputs from build-specific outputs.
- Preservation of parent-controlled dependency resolution.
- Actionable diagnostics for failed resolution.

### 3.2. Initial non-goals

The initial implementation does not attempt to provide:

- Globally optimal dependency resolution.
- Request-order-independent incremental resolution.
- Arbitrary rollback of CMake execution.
- Transparent isolation of arbitrary third-party CMake code.
- Multiple incompatible versions of the same package within one CMake build graph.
- General binary package management.
- A public package registry.
- Complete compatibility with every `find_package()` signature.
- Complete interception of every possible dependency acquisition mechanism.

Unsupported operations must have documented behavior.

## 4. Architecture

```text
Consumer
    │
    ├── find_package()
    ├── FetchContent_MakeAvailable()
    └── Explicit resolution API
                │
                ▼
        Integration Layer
                │
         PackageRequest
                │
                ▼
        Resolution Engine
          │     │     │
          │     │     └── Resolution Policy
          │     └──────── Resolution Context
          │
          ├── Candidate Registry
          │     ├── Workspace
          │     ├── Manifest
          │     ├── Overrides
          │     └── External registries
          │
          └── Selection Registry
                     │
              PackageSelection
                     │
                     ▼
                Materializer
                     │
          ┌──────────┼──────────┐
          │          │          │
       Source    Installed    Binary
          │
     Package Adapter
          │
      Source Cache
          │
      Acquisition
```

### 4.1. Ownership

| Owner | Responsibilities |
|---|---|
| Integration layer | Translate native build-system requests into internal requests. |
| Resolver | Discover candidates, select packages, and diagnose conflicts. |
| Candidate registry | Provide package metadata and available candidates. |
| Selection registry | Track materialized packages and resolution state. |
| Acquisition backend | Retrieve source inputs. |
| Source cache | Verify, prepare, store, and reuse source inputs. |
| Materializer | Make a selected package available to the consumer. |
| Package adapter | Implement package-specific semantics and integration. |
| Workspace adapter | Locate and configure the provider. |
| Toolchain and presets | Select compiler, platform, architecture, and build preferences. |
| Package | Define targets, components, generated artifacts, and installation rules. |
| Distribution tooling | Assemble distributable artifacts and verify installations. |

## 5. Data model

The internal data model should not depend on CMake variable naming conventions or FetchContent's internal state.

### 5.1. Package identity

```text
PackageIdentity
    id
    aliases
```

A package is the unit of versioning and configuration.

A component is a capability provided by a package.

A standalone build entry point does not necessarily imply a separate package identity.

Initially, an identity may be represented by a single string. The model should permit aliases, alternative providers, and repository-independent identities later.

### 5.2. Package metadata

```text
PackageMetadata
    identity
    version
    compatibility
    dependencies
    features
    public_interfaces
    adapter
```

Package metadata describes what a package provides and requires.

It must remain independent of how its contents are acquired.

### 5.3. Source specification

```text
SourceSpec
    kind
    location
    revision
    checksum
    transformations
```

Supported source kinds may eventually include:

- Local directories.
- Git repositories.
- Release archives.
- Individual headers.
- Internal mirrors.
- Content-addressed storage.

The initial implementation may support only local directories and Git repositories.

### 5.4. Package request

```text
PackageRequest
    identity
    version_constraint
    required
    quiet
    required_components
    optional_components
    configuration_constraints
    context
    requester
    original_arguments
```

A request describes what the consumer requires, not how the provider should acquire it.

Preserve the original arguments so unsupported requests can be delegated without reconstructing their syntax.

### 5.5. Resolution context

```text
ResolutionContext
    role
    platform
    architecture
    toolchain
    abi
    configuration_constraints
```

The context identifies the environment in which a package is required.

Initially, a single target context corresponding to the current configure is sufficient.

The model should permit host tools, cross-compilation, and independently built variants in the future.

A resolution context does not itself guarantee that incompatible variants can coexist within one CMake build graph.

### 5.6. Package selection

```text
PackageSelection
    identity
    context
    version
    origin
    source_identity
    source_directory
    binary_directory
    effective_configuration
    public_interfaces
    first_requester
    state
```

A selection records the package chosen for a particular context.

Selections are distinct from individual request results.

### 5.7. Request result

```text
RequestResult
    status
    selection
    component_results
    failure_reason
```

Distinguish at least:

```text
UNMANAGED
UNSUPPORTED
RESOLVED
UNAVAILABLE
CONFLICT
```

These internal results must not be conflated with the limited result protocol of CMake's dependency provider interface.

## 6. Resolution

### 6.1. Candidate discovery

The resolver obtains candidates from one or more registries.

Possible registries include:

- Workspace membership.
- Project-local manifests.
- Developer overrides.
- Installed package discovery.
- Organization-specific registries.
- Remote package registries.
- External package management systems.

The resolver must not depend directly on a particular manifest format or directory layout.

Initially, workspace and project-local JSON manifests are sufficient.

### 6.2. Selection policy

For a managed package, the default preference order is:

1. Explicit developer override.
2. Matching workspace package.
3. Compatible installed package.
4. Pinned external source.

The caller may override this order.

An explicit source-build requirement excludes installed packages.

Developer overrides must not be patched or modified automatically.

### 6.3. Incremental resolution

The initial resolver operates incrementally.

When a package is requested:

1. Identify the package and resolution context.
2. Check for an existing selection.
3. Validate the request against that selection if present.
4. Otherwise, discover candidates.
5. Select a candidate according to policy.
6. Materialize the candidate.
7. Record the effective selection.
8. Evaluate the request.

Once materialized, the selection is immutable for the lifetime of the build graph.

Incremental resolution may depend on request order.

The provider guarantees detection of incompatible subsequent requests, not discovery of a globally optimal solution.

### 6.4. Future resolution strategies

Keep the resolver replaceable.

Potential strategies include:

| Strategy | Behavior |
|---|---|
| Incremental | Select packages as requests arrive. |
| Pre-resolved | Collect declared constraints before materialization. |
| Locked | Use previously recorded selections. |
| Solver-based | Explore alternative candidates and backtrack before materialization. |

All strategies should share the same materialization and request-validation mechanisms.

A future resolver may construct a mutable dependency graph before committing its selections.

Do not assume that arbitrary CMake execution can be analyzed completely before configure.

### 6.5. Selection state

Track materialization state independently of request success.

```text
UNSEEN
   │
   ▼
RESOLVING
   │
   ├──► FAILED
   │
   ▼
MATERIALIZED
```

A failed lookup for an optional capability must not invalidate an otherwise successfully materialized package.

Re-entering a resolving package must produce a dependency-cycle diagnostic when the request cannot be satisfied without completing that package.

## 7. Version and component semantics

### 7.1. Version compatibility

Preserve native CMake version semantics where possible.

Support:

- Unconstrained requests.
- Minimum-version requests.
- Exact-version requests.
- Version ranges.
- Package-defined compatibility policies.

Do not assume that numeric ordering alone determines compatibility.

Use native package version files or package-specific adapters when available.

A source revision and a package version are distinct concepts.

### 7.2. Components

Components describe available public capabilities.

They do not necessarily describe configuration options.

Every request must independently evaluate its required and optional components.

| Request | Result |
|---|---|
| All required components available | Package available. |
| Optional component missing | Package available; component unavailable. |
| Required component missing | Request unavailable. |
| Incompatible version | Request unavailable or selection conflict. |

Component semantics belong to the package or its adapter.

Workspace conventions may map components directly to public targets, but the reusable provider must not require that mapping universally.

### 7.3. Configuration requirements

Distinguish:

- Components.
- Features.
- Configuration options.
- Binary variants.
- Build preferences.

An omitted configuration constraint accepts an existing compatible selection.

An explicit contradictory constraint must produce a conflict.

Initially, explicit configuration values may require equality.

Future resolution strategies may support additive features, mutually exclusive options, minimum requirements, and other package-defined constraint-combination rules.

## 8. CMake integration

### 8.1. Provider registration

Register the provider through `CMAKE_PROJECT_TOP_LEVEL_INCLUDES` before the first `project()`.

The top-level caller owns provider selection.

An embedded project must not replace its parent's provider, install prefix, or cache configuration.

Separate provider registration from reusable resolution functions.

Provide an explicit resolution helper for environments where another provider owns the CMake hook.

### 8.2. Request interpretation

Initially support the `FIND_PACKAGE` provider method.

Use `cmake_parse_arguments()` where appropriate, supplemented by parsing for positional version arguments and CMake-specific grammar.

Do not assume that every `find_package()` signature can be represented by a simple keyword parser.

Preserve unsupported signatures and delegate them with their original arguments, subject to the managed-package consistency policy.

### 8.3. Provider result limitations

CMake's `FIND_PACKAGE` provider protocol distinguishes a successful provider result from delegation to native package discovery.

It does not directly represent a handled-but-unavailable result.

Consequently, returning `<package>_FOUND` as false is insufficient to prevent native discovery from selecting another package.

The integration layer must define how internal resolution results are represented.

Possible mechanisms include:

- Native delegation for unmanaged requests.
- Controlled package redirects for managed requests.
- Explicit diagnostics for unrecoverable conflicts.

A redirect may act as a routing mechanism to the selected package, with compatibility validation performed by its config file.

The precise redirect protocol must be verified across supported CMake versions and request signatures before becoming a guaranteed mechanism.

### 8.4. Native installed-package discovery

Use native `find_package()` with `BYPASS_PROVIDER` when probing installed packages.

Preserve the original version and component requirements.

Account for required-package behavior when performing a non-fatal probe.

A failed package lookup may leave imported targets or other side effects.

Do not assume that a failed lookup can be rolled back.

When safe fallback cannot be established, report the failure rather than attempting to materialize a conflicting package.

### 8.5. Imported target visibility

The visibility of materialized public targets must agree with the scope of the selection registry.

A configure-wide selection must not refer exclusively to targets visible in an unrelated directory scope.

Use appropriate imported-target visibility mechanisms and package adapters.

Account for the separate visibility rules of alias targets.

### 8.6. FetchContent integration

Future versions may support `FETCHCONTENT_MAKEAVAILABLE_SERIAL`.

Both provider methods should share package identity, source caching, and selection state.

The initial implementation may leave direct FetchContent requests unmanaged.

Document that unmanaged acquisition can bypass provider-specific reproducibility and offline guarantees.

### 8.7. Provider composition

CMake permits only one active dependency provider.

Keep the resolution API independent of the registration hook so an enclosing dispatcher or another integration layer can invoke it explicitly.

Do not assume the existence of native provider chaining.

## 9. Acquisition and source caching

### 9.1. Source identity

Compute source identity from the immutable acquisition inputs and transformations.

Conceptually:

```text
SourceIdentity = hash(
    acquisition kind,
    canonical source location,
    immutable revision or checksum,
    transformation inputs
)
```

A package version alone is not a sufficient cache key.

Different forks, revisions, or patches must not accidentally share a prepared source entry.

### 9.2. Shared source cache

Share prepared source inputs across independent build trees.

```text
workspace/
├── .dependencies/
│   ├── sources/
│   │   ├── <source-identity-a>/
│   │   └── <source-identity-b>/
│   └── locks/
├── build/
│   ├── workspace/
│   ├── package-a/
│   └── package-b/
└── packages/
```

Each configure owns its build outputs.

Do not share compiler-specific build directories merely because their source identities match.

### 9.3. Cache population

Cache population must:

1. Acquire an entry-specific lock.
2. Check for a complete existing entry.
3. Acquire the pinned inputs.
4. Verify their identity or checksum.
5. Apply declared transformations.
6. Publish the completed entry.
7. Release the lock.

Incomplete entries must not be treated as valid cache hits.

Interrupted operations must be recoverable.

Prefer staging and atomic publication where supported.

### 9.4. Source immutability

Treat completed cache entries as immutable.

Packages that modify their source directories require private working trees or another isolation mechanism.

```text
Immutable source cache
    │
    ├── Read-only source consumption
    │       ├── Build A
    │       └── Build B
    │
    └── Private working tree
            └── Build C
```

Acquisition locks alone do not protect shared sources from build-time modification.

### 9.5. Offline operation

Offline mode must prohibit network acquisition by managed acquisition backends.

On a cache miss, report:

- Package identity.
- Required revision or checksum.
- Expected cache location.
- Available local overrides.

A provider-level offline policy is not a sandbox for arbitrary third-party build scripts.

Test offline behavior with network access independently disabled.

### 9.6. Future extensions

Keep acquisition and caching separate from materialization to permit:

- Archive acquisition.
- Mirrors.
- Remote content-addressed storage.
- Read-only caches.
- Cache export and import.
- Offline source bundles.
- Cache verification and garbage collection.

## 10. Materialization

A materializer makes a selected package available to consumers.

Potential materializers include:

| Kind | Mechanism |
|---|---|
| Workspace source | `add_subdirectory()` |
| External CMake source | FetchContent or `add_subdirectory()` |
| Installed package | Native package discovery |
| Header-only package | Interface targets |
| Prebuilt package | Imported targets and package metadata |
| External build | Independent build and installation |
| Generated package | Generated artifacts and targets |

The initial implementation supports workspace sources, external CMake sources, and installed packages.

Acquisition must not implicitly materialize a package.

A prepared source may be reused by different materializers.

External builds require an explicit mechanism for exposing their interfaces and build dependencies to the consuming graph.

## 11. Package adapters

Keep package-specific behavior outside the generic resolver.

An adapter may provide operations for:

```text
validate_version
validate_components
prepare_configuration
prepare_source
materialize
expose_package_interface
```

Adapters may handle:

- Non-standard target names.
- Package-specific compatibility rules.
- Feature and option translation.
- Legacy CMake policies.
- Source tree mutation.
- Custom component semantics.
- Non-CMake build systems.
- Alternative package metadata formats.

Initially, a default adapter and explicitly registered CMake functions are sufficient.

A dynamic plugin system is not required.

Adapters execute trusted code and are not a security isolation boundary.

## 12. Resolution policy

Keep independent policy dimensions separate.

```text
ResolutionPolicy
    resolution_strategy
    origin_preference
    network_policy
    cache_policy
    verification_policy
    conflict_policy
```

Examples:

| Dimension | Values |
|---|---|
| Resolution | Incremental, pre-resolved, locked |
| Origin | Workspace, installed, source, binary |
| Network | Allowed, offline |
| Cache | Read-write, read-only, disabled |
| Verification | Strict, development |
| Conflict | Strict, explicitly relaxed |

Allow workspace-wide defaults and package-specific overrides.

Lower-level configuration must not silently weaken mandatory constraints imposed by the enclosing build.

A relaxed conflict policy must not claim that an incompatible package satisfies a request.

## 13. Manifests and lockfiles

### 13.1. Manifest responsibilities

Keep the following information logically distinct:

- Workspace membership.
- Package metadata.
- Dependency constraints.
- Acquisition specifications.
- Configuration requirements.
- Resolution policies.
- Resolved selections.

These may initially reside in a small number of JSON files.

The file layout is not part of the resolver's fundamental data model.

### 13.2. Illustrative manifest

```json
{
  "schema_version": 1,
  "packages": {
    "codec": {
      "path": "libraries/codec",
      "version": "1.2.0"
    }
  },
  "dependencies": {
    "fmt": {
      "version": "11.1.4",
      "source": {
        "kind": "git",
        "repository": "https://github.com/fmtlib/fmt.git",
        "revision": "<immutable-commit>"
      }
    }
  }
}
```

The schema is illustrative and is not a standardized CMake format.

Version the schema explicitly.

### 13.3. Lockfile responsibilities

Distinguish three forms of locking:

| Lock type | Fixed information |
|---|---|
| Source lock | Immutable source inputs and transformations |
| Resolution lock | Selected package versions, origins, and configurations |
| Binary lock | Build environment and artifact identities |

Initially implement source locking.

Ordinary configuration must not silently update lockfiles.

A deliberate update operation may resolve mutable references into immutable revisions.

Future resolution strategies may record complete selections and dependency graphs.

### 13.4. Reproducibility

Source reproducibility does not imply resolution reproducibility.

Allowing installed packages means different environments may select different compatible packages.

A resolution lock must define how installed-package identities are verified or whether installed packages are permitted at all.

Binary reproducibility requires additional guarantees beyond either source or resolution locking.

## 14. Workspace and standalone configuration

A workspace adapter locates and configures the reusable provider.

```text
workspace/
├── workspace.json
├── workspace.lock.json
├── CMakeLists.txt
├── cmake/
│   └── WorkspaceBootstrap.cmake
├── vendor/
│   └── dependency-provider/
└── packages/
    ├── codec/
    │   ├── CMakeLists.txt
    │   └── dependencies.json
    └── renderer/
        ├── CMakeLists.txt
        └── dependencies.json
```

The workspace root and configure root are distinct.

The provider should accept an explicit workspace root or permit the adapter to discover the nearest workspace marker.

Discovery must terminate at the filesystem root.

Support direct configuration without requiring Git metadata, a preset, or a particular checkout depth.

The workspace adapter must ensure that the package serving as the configure entry point is not accidentally materialized again as a dependency.

Independent configure operations may select different package versions while sharing the same source cache.

## 15. Target and component contract

Packages define stable public interfaces.

A workspace may adopt the naming convention:

```text
<namespace>::<package>
<namespace>::<package>::<component>
```

The provider must not hard-code a namespace.

However, a package's public namespace is part of its consumer-facing API and should remain stable across ordinary configurations.

Use native target usage requirements:

- `PRIVATE` for implementation requirements.
- `PUBLIC` for requirements shared with consumers.
- `INTERFACE` for consumer-only requirements.

Propagate definitions affecting public layouts, inline functions, and templates.

Keep development diagnostics and warning policies private.

Ordinary libraries should honor `BUILD_SHARED_LIBS` unless their artifact type requires explicit linkage.

The enclosing build owns linkage preferences.

## 16. Generated artifacts and host tools

Each generated artifact must have exactly one producer.

Shared generated headers should have an owning interface target that provides:

- Include directories.
- Build ordering.
- Public header file sets.
- Installation metadata.

Consumers link the owning target instead of reconstructing generated paths.

During cross-compilation, generators must be executable on the build machine.

Host and target dependencies may share source identities while requiring different materialization contexts.

Do not assume that target executables can run during the build.

Use private build directories or independent builds where required.

## 17. Installation and relocation

Installed packages must work without the dependency provider.

Use native CMake package exports and configuration files.

Package configuration files must:

- Restore stable public interfaces.
- Evaluate requested components on each lookup.
- Locate dependencies referenced by exported interfaces.
- Avoid references to original source and build directories.
- Preserve relocation.

Dependencies referenced by exported interfaces include static-library private dependencies when they remain necessary for consumer linking.

Use header file sets to install public and interface headers, including generated headers.

Packages supporting shared-library builds must handle platform-specific symbol visibility and runtime artifact requirements.

Distribution tooling remains responsible for assembling runtime dependencies and distributable artifacts.

Verify installations by relocating them and building an independent consumer with the original source and build trees unavailable.

## 18. Diagnostics and observability

Record resolution decisions as structured events.

```text
ResolutionEvent
    requester
    dependency_chain
    request
    candidate
    decision
    reason
```

Diagnostics should explain:

- Why a candidate was selected.
- Why another candidate was rejected.
- Which requester established the current selection.
- Which constraints conflict.
- Whether a source cache entry was reused.
- Which acquisition or materialization operation failed.

Structured events may later support:

- Dependency graph inspection.
- Resolution explanations.
- Lockfile generation.
- Cache statistics.
- IDE integration.
- License reporting.
- SBOM generation.

Additional metadata may be necessary for complete license and SBOM reporting.

## 19. Distribution and bootstrap

Distribute the provider as an independent, versioned project.

Each workspace pins a provider revision.

Offline source distributions must contain a usable provider before dependency acquisition begins.

Support a local development override without rewriting the workspace pin.

Resolve provider-owned templates relative to the provider module.

Resolve workspace-owned paths relative to the declaring workspace or manifest according to the documented schema.

Keep project-specific patches, policies, and build workarounds in the consuming project or its adapters.

## 20. Implementation sequence

### Phase 1 — Minimal integration

Implement:

- Provider registration.
- Basic `find_package()` request interpretation.
- Workspace discovery.
- Local manifests.
- Incremental resolution.
- Selection registry.
- Native installed-package discovery.
- Workspace source materialization.

### Phase 2 — External acquisition

Implement:

- Pinned Git acquisition.
- Shared source cache.
- Entry-specific locking.
- Interrupted-write recovery.
- Source verification.
- Offline mode.
- Developer overrides.

### Phase 3 — Correctness and interoperability

Implement:

- Repeated request validation.
- Version and component semantics.
- Configuration conflict detection.
- Package adapters.
- Managed-package failure handling.
- Imported-target visibility.
- Embedded-project integration.

### Phase 4 — Package conventions

Establish:

- Stable public targets.
- Shared generated-header ownership.
- Static and shared builds.
- Native installation and relocation.
- Independent consumer tests.

### Phase 5 — Optional extensions

Evaluate according to demonstrated requirements:

- Direct FetchContent interception.
- Additional acquisition backends.
- Pre-resolved dependency graphs.
- Resolution lockfiles.
- Host dependency resolution.
- External build materializers.
- Binary caches.
- Additional package metadata formats.
- Integration with existing package management systems.

## 21. Acceptance tests

| Area | Required evidence |
|---|---|
| Version validation | Exact versions, ranges, compatibility policies, incompatible requests |
| Components | Required and optional components, repeated lookups, failed lookup recovery |
| Selection consistency | Diamond dependencies, reversed request order, conflicting configurations |
| Cycles | Dependency-chain diagnostics |
| Provider protocol | Managed failures do not silently select incompatible alternatives |
| Native discovery | Failed package configs with side effects |
| Target visibility | Reuse across sibling directories |
| Standalone builds | Configure individual packages without duplicate materialization |
| Embedded builds | Preserve parent provider and install settings |
| Cache concurrency | Concurrent acquisition and interrupted-write recovery |
| Cache immutability | Detect or isolate source-mutating packages |
| Offline operation | Configure with network access disabled |
| Linkage | Independent static and shared builds |
| Generated headers | Single producer, parallel build ordering, incremental regeneration |
| Installation | Relocated installation consumed without provider |
| Static dependencies | Exported link-only dependencies remain resolvable |
| Cross-compilation | Host tools and target libraries use appropriate environments |
| Distribution | Configure from source archives without Git metadata |
| Compatibility | Supported CMake versions, generators, and toolchains |

For incremental resolution, reversed request-order tests verify consistency and conflict detection rather than requiring identical selections.

## 22. Open decisions

The following decisions remain intentionally open:

- Exact manifest and lockfile schemas.
- Public resolver and adapter APIs.
- Package identity naming conventions.
- Managed-package redirect and negative-result protocol.
- Minimum supported CMake version.
- Provider release and bootstrap mechanism.
- Whether to reuse CPM or other acquisition infrastructure.
- Scope of direct FetchContent interception.
- Representation of package-specific version compatibility.
- Configuration constraint syntax.
- Host and target context representation.
- Conditions for introducing pre-resolution.
- Binary artifact identity and caching.
- Support for declarative package metadata such as CPS.

Start evaluation with CMake 3.24 for dependency provider integration and CMake 3.28 for workspaces relying on modern generated-header behavior.

Do not raise package minimum versions without a concrete requirement.

## 23. Architectural invariants

The following invariants should survive future implementation changes:

1. Package identity is independent of acquisition.
2. Package metadata is independent of source location.
3. Resolution is independent of materialization.
4. Acquisition is independent of materialization.
5. Source identity is independent of binary identity.
6. Request evaluation is independent of selection state.
7. Package-specific semantics are extensible.
8. Materialized selections are not silently replaced.
9. Shared source inputs are immutable.
10. CMake is an integration layer, not the fundamental dependency data model.
11. Installed packages remain usable without the provider.
12. The enclosing build retains control over its dependency resolution policy.
