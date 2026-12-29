cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/plugins-${nonce}")
file(MAKE_DIRECTORY "${root}")
set(src "${CMAKE_CURRENT_LIST_DIR}")
set(plugin "-DSHUTTLE_PLUGINS=${src}/Fixture.cmake")
set(workspace "-DSHUTTLE_WORKSPACE=${src}")
set(lock "-DSHUTTLE_SOURCE_LOCK=${root}/lock.json")
set(tool "${CMAKE_COMMAND}" "${workspace}" "${plugin}" "${lock}")
set(script "${repo}/cmake/ShuttleTool.cmake")
set(
  configure
  "${CMAKE_COMMAND}"
  -S
  "${src}"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  -DSHUTTLE_AUTO_WORKSPACE=ON
  "${plugin}"
)

include("${src}/../common/ValidateDocument.cmake")
validate_document(workspace-v2 "${src}/workspace.json" TRUE)
execute_process(
  COMMAND ${configure} -B "${root}/plugin" "-DSHUTTLE_GRAPH_LOCK=${root}/backend.json" -DSHUTTLE_GRAPH_ACTION=CREATE
  COMMAND_ERROR_IS_FATAL ANY
)
validate_document(graph-v1 "${root}/backend.json" TRUE)

function(expect_error reason)
  execute_process(COMMAND ${ARGN} RESULT_VARIABLE rc ERROR_VARIABLE error OUTPUT_QUIET)
  string(REGEX REPLACE "[ \r\n\t]+" " " error "${error}")
  if(rc EQUAL 0 OR NOT error MATCHES "${reason}")
    message(FATAL_ERROR "Expected ${reason} from ${ARGN}, got ${error}")
  endif()
endfunction()

# A manifest can reference names only. Nothing in its directory is auto-loaded.
expect_error(
  "unregistered REGISTRY"
  "${CMAKE_COMMAND}"
  "${workspace}"
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)
expect_error(
  "absolute paths"
  ${tool}
  -DSHUTTLE_PLUGINS=Fixture.cmake
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)
expect_error(
  "must return a v2 registry"
  ${tool}
  -DCASE=bad_catalog
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)
expect_error(
  "omitted requested package"
  ${tool}
  -DCASE=incomplete
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)
expect_error(
  "unregistered BACKEND"
  ${tool}
  -DSHUTTLE_PIN_Beta=1.0
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)
expect_error(
  "does not support OFFLINE"
  ${tool}
  -DCASE=limited
  -DSHUTTLE_OFFLINE=ON
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)
expect_error(
  "does not support READ_ONLY"
  ${tool}
  -DCASE=limited
  -DSHUTTLE_CACHE_READ_ONLY=ON
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)

execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=PLAN -P "${script}" ERROR_VARIABLE plan COMMAND_ERROR_IS_FATAL ANY)
string(JSON backend GET "${plan}" packages beta-id backend)
string(JSON count LENGTH "${plan}" packages)
if(NOT backend STREQUAL "dummy" OR NOT count EQUAL 2 OR plan MATCHES "debug;test|b;2")
  message(FATAL_ERROR "Unexpected plan ${plan}")
endif()
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=CREATE -P "${script}" COMMAND_ERROR_IS_FATAL ANY)
file(READ "${root}/lock.json" contents)
string(JSON kind GET "${contents}" sources Alpha kind)
string(JSON first GET "${contents}" sources Alpha pin)
string(JSON second GET "${contents}" sources beta-id pin)
if(NOT kind STREQUAL "backend" OR NOT first STREQUAL second OR contents MATCHES "debug;test|b;2")
  message(FATAL_ERROR "Unexpected backend lock ${contents}")
endif()
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=VERIFY -P "${script}" COMMAND_ERROR_IS_FATAL ANY)
expect_error(
  "changed pin"
  ${tool}
  -DCASE=changed
  -DSHUTTLE_ACTION=VERIFY
  -P
  "${script}"
)
expect_error(
  "failed VERIFY"
  ${tool}
  -DCASE=unverified
  -DSHUTTLE_ACTION=VERIFY
  -P
  "${script}"
)
expect_error(
  "does not support PREFETCH"
  ${tool}
  -DCASE=limited
  -DSHUTTLE_ACTION=PREFETCH
  -P
  "${script}"
)
expect_error(
  "does not support PREFETCH"
  ${tool}
  -DCASE=limited
  -Dplugin_PREFETCH=dummy_verify
  -DSHUTTLE_ACTION=PREFETCH
  -P
  "${script}"
)
expect_error("cannot replay external plugins" ${tool} -DSHUTTLE_ACTION=BUNDLE -P "${script}")
execute_process(
  COMMAND ${tool} -DSHUTTLE_ACTION=PREFETCH "-DMARKER=${root}/fetched" -P "${script}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=VERIFY_CACHE -P "${script}" COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=CACHE_STATUS -P "${script}" ERROR_VARIABLE status COMMAND_ERROR_IS_FATAL ANY)
string(JSON state GET "${status}" Beta)
if(NOT state STREQUAL "EXTERNAL" OR NOT EXISTS "${root}/fetched")
  message(FATAL_ERROR "Expected external cache ownership")
endif()

# Graph replay must reject a changed transitive identity before creating targets.
set(graph "-DSHUTTLE_GRAPH_LOCK=${root}/graph.json")
execute_process(
  COMMAND ${configure} -B "${root}/app" "${lock}" "${graph}" -DSHUTTLE_GRAPH_ACTION=CREATE
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(COMMAND ${configure} -B "${root}/app" "${graph}" COMMAND_ERROR_IS_FATAL ANY)
expect_error(
  "lock divergence"
  ${configure}
  -B
  "${root}/drift"
  "${graph}"
  -DCASE=changed
  "-DMARKER=${root}/unexpected"
)
if(EXISTS "${root}/unexpected")
  message(FATAL_ERROR "Materialized before lock check")
endif()
expect_error("did not provide test::beta" ${configure} -B "${root}/broken" -DCASE=missing_target)
execute_process(
  COMMAND ${configure} -B "${root}/policy" -DCASE=policy -DSHUTTLE_OFFLINE=ON -DSHUTTLE_CACHE_READ_ONLY=ON
  COMMAND_ERROR_IS_FATAL ANY
)

file(WRITE "${root}/duplicate.cmake" [[shuttle_register_registry_plugin(NAME fixture API_VERSION 1 QUERY fixture_query)]])
file(WRITE "${root}/unsupported.cmake" [[shuttle_register_registry_plugin(NAME old API_VERSION 2 QUERY fixture_query)]])
file(WRITE "${root}/missing.cmake" [[shuttle_register_backend(NAME empty API_VERSION 1 RESOLVE fixture_query)]])
set(duplicate "duplicate REGISTRY")
set(unsupported "API_VERSION 1")
set(missing "defined MATERIALIZE callback")
foreach(case IN ITEMS duplicate unsupported missing)
  file(WRITE "${root}/wrapper.cmake" "include(\"${src}/Fixture.cmake\")\ninclude(\"${root}/${case}.cmake\")\n")
  expect_error(
    "${${case}}"
    ${tool}
    "-DSHUTTLE_PLUGINS=${root}/wrapper.cmake"
    -Dplugin_MATERIALIZE=dummy_materialize
    -Dplugin_VERIFY=dummy_verify
    -DSHUTTLE_ACTION=PLAN
    -P
    "${script}"
  )
endforeach()
set(mixed "${CMAKE_COMMAND}" "-Drepo=${repo}")
execute_process(COMMAND ${mixed} -P "${src}/Mixed.cmake" COMMAND_ERROR_IS_FATAL ANY)
expect_error("missing source lock" ${mixed} "-DSHUTTLE_SOURCE_LOCK=${root}/missing.json" -P "${src}/Mixed.cmake")
foreach(case IN ITEMS overlap late)
  expect_error("conflicting ownership of Common" ${mixed} "-DCASE=${case}" -P "${src}/Mixed.cmake")
endforeach()

# Relative paths in settings belong to the manifest that declares them.
set(settings_src "${src}/settings")
set(settings_args "-DSHUTTLE_PLUGINS=${settings_src}/Plugin.cmake" "-DSETTINGS_ROOT=${settings_src}" "-DSHUTTLE_WORKSPACE=${settings_src}")
set(settings_lock "-DSHUTTLE_SOURCE_LOCK=${root}/settings.json")
foreach(action IN ITEMS CREATE VERIFY PREFETCH)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" ${settings_args} "${settings_lock}" "-DSHUTTLE_ACTION=${action}" -P "${script}"
    COMMAND_ERROR_IS_FATAL ANY
  )
endforeach()
# The same workspace in another directory has to satisfy the lock.
file(COPY "${settings_src}/" DESTINATION "${root}/moved")
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" "-DSHUTTLE_PLUGINS=${root}/moved/Plugin.cmake" "-DSETTINGS_ROOT=${root}/moved" "-DSHUTTLE_WORKSPACE=${root}/moved" "${settings_lock}"
    -DSHUTTLE_ACTION=VERIFY -P "${script}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" -S "${settings_src}" -B "${root}/settings" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" ${settings_args}
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${root}")
