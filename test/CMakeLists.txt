function(shuttle_add_configure_test name fixture provider)
  add_test(
    NAME "shuttle.${name}"
    COMMAND
      "${CMAKE_COMMAND}" "-Dsource_dir=${CMAKE_CURRENT_SOURCE_DIR}/${fixture}" "-Dbinary_dir=${CMAKE_CURRENT_BINARY_DIR}/${name}" "-Dprovider=${provider}"
      ${ARGN} -P "${CMAKE_CURRENT_SOURCE_DIR}/RunConfigure.cmake"
  )
endfunction()

set(shuttle_provider "${PROJECT_SOURCE_DIR}/cmake/ShuttleProvider.cmake")

shuttle_add_configure_test(workspace workspace "${shuttle_provider}")
shuttle_add_configure_test(unmanaged unmanaged "${shuttle_provider}")
shuttle_add_configure_test(cycle cycle "${shuttle_provider}" "-Dexpected_error=CycleA -> CycleB -> CycleA")

set(redirect_provider "${CMAKE_CURRENT_SOURCE_DIR}/redirect/Provider.cmake")

shuttle_add_configure_test(redirect.requests redirect "${redirect_provider}" -Dfixture_case=Requests)
shuttle_add_configure_test(
  redirect.required_failure
  redirect
  "${redirect_provider}"
  -Dfixture_case=RequiredFailure
  "-Dexpected_error=RedirectFixture: missing required component"
)
shuttle_add_configure_test(redirect.version_fallback redirect "${redirect_provider}" -Dfixture_case=VersionFallback)

function(shuttle_expect_error name case message)
  shuttle_add_configure_test(${name} registry "${shuttle_provider}" "-Dfixture_case=${case}" "-Dexpected_error=${message}")
endfunction()
shuttle_expect_error(duplicate Duplicate "duplicate registration of Two")
shuttle_expect_error(alias_collision Alias "duplicate registration of Alternate")
shuttle_expect_error(target_collision Collision "target already exists: fixture::workspace")
shuttle_expect_error(missing_target Missing "Two did not provide absent")

shuttle_add_configure_test(requests common/requests "${shuttle_provider}")
shuttle_add_configure_test(required common/requests "${shuttle_provider}" -Dfixture_case=Required "-Dexpected_error=Managed missing required component absent")

shuttle_add_configure_test(manifest manifest "${shuttle_provider}")
shuttle_add_configure_test(standalone manifest/nested/entry "${shuttle_provider}")
shuttle_add_configure_test(override manifest "${shuttle_provider}" -Dfixture_case=Override)
shuttle_add_configure_test(embedded embedded "${CMAKE_CURRENT_SOURCE_DIR}/embedded/Parent.cmake")

add_test(NAME shuttle.cache COMMAND "${CMAKE_COMMAND}" "-Dprovider=${shuttle_provider}" -P "${CMAKE_CURRENT_SOURCE_DIR}/cache/Run.cmake")

shuttle_add_configure_test(installed common/installed "${shuttle_provider}")
shuttle_add_configure_test(shorthand common/installed "${shuttle_provider}" -Dfixture_case=Shorthand)
shuttle_add_configure_test(fallback common/installed "${shuttle_provider}" -Dfixture_case=Fallback)
shuttle_add_configure_test(side_effects common/installed "${shuttle_provider}" -Dfixture_case=SideEffects "-Dexpected_error=left targets behind")
shuttle_add_configure_test(diamond common/options "${shuttle_provider}")
shuttle_add_configure_test(reverse common/options "${shuttle_provider}" -Dfixture_case=Reverse)
shuttle_add_configure_test(conflict common/options "${shuttle_provider}" -Dfixture_case=Conflict "-Dexpected_error=conflicting option")

foreach(shared IN ITEMS ON OFF)
  add_test(
    NAME shuttle.shared_${shared}
    COMMAND
      "${CMAKE_COMMAND}" "-Dshared=${shared}" "-Dprovider=${shuttle_provider}" "-Dexample=${PROJECT_SOURCE_DIR}/example/use_provider"
      "-Dgenerator=${CMAKE_GENERATOR}" -P "${CMAKE_CURRENT_SOURCE_DIR}/Relocate.cmake"
  )
endforeach()

if(PROJECT_IS_TOP_LEVEL)
  add_test(
    NAME shuttle.distribution
    COMMAND
      "${CMAKE_COMMAND}" "-Dbuild=${PROJECT_BINARY_DIR}" "-Dgenerator=${CMAKE_GENERATOR}" "-Dexpected_version=${PROJECT_VERSION}"
      "-Dversion_suffix=${SHUTTLE_VERSION_SUFFIX}" -P "${CMAKE_CURRENT_SOURCE_DIR}/distribution/Run.cmake"
  )
endif()

shuttle_add_configure_test(unsupported common/requests "${shuttle_provider}" -Dfixture_case=Module "-Dexpected_error=unsupported search argument MODULE")
shuttle_add_configure_test(unknown_version common/requests "${shuttle_provider}" -Dfixture_case=Unknown)
shuttle_add_configure_test(conflict_reverse common/options "${shuttle_provider}" -Dfixture_case=ReverseConflict "-Dexpected_error=conflicting option")

foreach(mode IN ITEMS Provider Explicit Native)
  set(hook "${shuttle_provider}")
  if(NOT mode STREQUAL "Provider")
    set(hook "")
  endif()
  shuttle_add_configure_test(matrix_${mode} matrix "${hook}" "-Dfixture_case=${mode}")
endforeach()

shuttle_add_configure_test(policy matrix "${shuttle_provider}" -Dfixture_case=Policy)

shuttle_add_configure_test(competing matrix "${shuttle_provider}" -Dfixture_case=Collision "-Dexpected_error=competing redirect")
shuttle_add_configure_test(reconfigure matrix "${shuttle_provider}" -Dfixture_case=Provider -Drepeat_configure=ON)

function(shuttle_script name)
  add_test(
    NAME shuttle.${name}
    COMMAND "${CMAKE_COMMAND}" "-Drepo=${PROJECT_SOURCE_DIR}" "-Dprovider=${shuttle_provider}" -P "${CMAKE_CURRENT_SOURCE_DIR}/${name}/Run.cmake"
  )
endfunction()
shuttle_script(entries)

shuttle_add_configure_test(parent_override manifest "${shuttle_provider}" -Dfixture_case=ParentOverride)
shuttle_add_configure_test(parent_conflict manifest "${shuttle_provider}" -Dfixture_case=ParentConflict "-Dexpected_error=duplicate manifest declaration")

add_test(NAME shuttle.bundle COMMAND "${CMAKE_COMMAND}" "-Drepo=${PROJECT_SOURCE_DIR}" -P "${CMAKE_CURRENT_SOURCE_DIR}/common/Bundle.cmake")

shuttle_script(graph)

shuttle_script(contexts)

foreach(order IN ITEMS FindFirst ContentFirst)
  shuttle_add_configure_test(content_${order} content "${shuttle_provider}" "-Dfixture_case=${order}" -Dfetchcontent=ON)
endforeach()

shuttle_script(upstream)

shuttle_script(upgrade)
set_tests_properties(shuttle.upgrade PROPERTIES SKIP_REGULAR_EXPRESSION "Upgrade test skipped outside a Git checkout")

foreach(mode IN ITEMS Scoped Late Locked)
  set(expect "")
  if(mode STREQUAL "Locked")
    set(expect "-Dexpected_error=locked source override")
  endif()
  shuttle_add_configure_test(origin_${mode} origin "${shuttle_provider}" "-Dfixture_case=${mode}" ${expect})
endforeach()

foreach(mode IN ITEMS INCREMENTAL PLANNED STRICT)
  shuttle_add_configure_test(inspection_${mode} inspection "${shuttle_provider}" "-Dfixture_case=${mode}")
endforeach()

foreach(mode IN ITEMS Source NativeFirst NativeRepeat)
  shuttle_add_configure_test(edge_${mode} edges "${shuttle_provider}" "-Dfixture_case=${mode}")
endforeach()

foreach(
  mode
  IN
  ITEMS Minimum Weaker Reuse NativeReuse Exact Range RangeReuse Conflict
)
  shuttle_add_configure_test(version_${mode} edge_versions "${shuttle_provider}" "-Dfixture_case=${mode}")
endforeach()

shuttle_add_configure_test(version_native_policy edge_versions "${shuttle_provider}" -Dfixture_case=NativePolicy "-Dexpected_error=rejected caller version 1")

foreach(mode IN ITEMS Subdir Options Entry)
  shuttle_add_configure_test(materialize_${mode} materialize "${shuttle_provider}" "-Dfixture_case=${mode}")
endforeach()

foreach(mode IN ITEMS Local Pinned)
  shuttle_add_configure_test(no_cmakelists_${mode} no_cmakelists "${shuttle_provider}" "-Dfixture_case=${mode}" "-Dexpected_error=tiny has no CMakeLists.txt")
endforeach()
# CMake wraps this longer message, so match a single word.
shuttle_add_configure_test(no_cmakelists_Candidate no_cmakelists "${shuttle_provider}" -Dfixture_case=Candidate "-Dexpected_error=adapter")
foreach(mode IN ITEMS LocalAdapter PinnedAdapter)
  shuttle_add_configure_test(no_cmakelists_${mode} no_cmakelists "${shuttle_provider}" "-Dfixture_case=${mode}")
endforeach()

shuttle_script(candidates)
shuttle_add_configure_test(candidate_range candidate_range "${shuttle_provider}")
shuttle_add_configure_test(candidate_range_locked candidate_range "${shuttle_provider}" -Dfixture_case=Locked)

shuttle_script(solver)

shuttle_script(acquisition)

shuttle_script(binary)

shuttle_script(catalog)

shuttle_script(hardening)

add_test(NAME shuttle.pure COMMAND "${CMAKE_COMMAND}" -P "${PROJECT_SOURCE_DIR}/example/pure_cmake/Run.cmake")

shuttle_script(schema)
shuttle_script(bootstrap)
shuttle_script(conditions)
shuttle_script(plugins)
shuttle_script(plugin_cli)
shuttle_script(git_refs)

get_property(shuttle_tests DIRECTORY PROPERTY TESTS)
set_tests_properties(${shuttle_tests} PROPERTIES ENVIRONMENT "CMAKE_GENERATOR=${CMAKE_GENERATOR}")

cmake_path(GET CMAKE_COMMAND PARENT_PATH program_dir)
set_property(TEST shuttle.pure APPEND PROPERTY ENVIRONMENT "CMAKE_PROGRAM_PATH=${program_dir}" "CMAKE_PREFIX_PATH=${program_dir}")
