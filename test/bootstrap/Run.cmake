cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(work "${CMAKE_CURRENT_BINARY_DIR}/helper ${nonce}")
set(root "${work}/src")
set(helper "${repo}/shuttle.cmake")
set(cli "${CMAKE_COMMAND}" -P "${helper}" --)
file(
  WRITE "${root}/workspace.jsonc"
  [[{
  // No Shuttle calls are needed in the consumer.
  "schema_version": 2,
  "dependencies": {"Demo": {"candidates": [{"kind": "local", "path": "lib"}]}}
}]]
)
file(WRITE "${root}/lib/CMakeLists.txt" "add_library(demo INTERFACE)\nadd_library(Demo::Demo ALIAS demo)\n")
file(WRITE "${work}/hook.cmake" "set(hook_loaded TRUE)\n")
file(
  WRITE "${root}/app/CMakeLists.txt"
  [[cmake_minimum_required(VERSION 3.24)
project(Consumer LANGUAGES NONE)
if(NOT hook_loaded OR NOT test_list STREQUAL "one;two words")
  message(FATAL_ERROR "Lost initial hook or forwarded arguments")
endif()
if(NOT test_literal STREQUAL [==[left[;two words;]=];${literal}]==] OR NOT DEFINED test_empty OR NOT test_empty STREQUAL "" OR DEFINED test_removed)
  message(FATAL_ERROR "Altered forwarded cache arguments: '${test_literal}', '${test_empty}', '${test_removed}'")
endif()
list(LENGTH CMAKE_PROJECT_TOP_LEVEL_INCLUDES count)
if(NOT count EQUAL 2)
  message(FATAL_ERROR "Unexpected hooks: ${CMAKE_PROJECT_TOP_LEVEL_INCLUDES}")
endif()
find_package(Demo REQUIRED)
if(NOT TARGET Demo::Demo)
  message(FATAL_ERROR "Missing dependency")
endif()
find_package(Demo QUIET COMPONENTS missing OPTIONAL_COMPONENTS extra)
if(Demo_FOUND)
  message(FATAL_ERROR "Unexpected component")
endif()
]]
)

# The working directory has no manifest. Discovery must start at -S.
set(configure -S "${root}/app" -B "${work}/build dir")
if(NOT "$ENV{CMAKE_GENERATOR}" STREQUAL "")
  list(APPEND configure -G "$ENV{CMAKE_GENERATOR}")
endif()
execute_process(
  COMMAND
    ${cli} configure ${configure} "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${work}/hook.cmake" "-Dtest_list=one;two words" -D
    [==[test_literal:STRING=left[;two words;]=];${literal}]==] -Dtest_empty:STRING= -Dtest_removed:STRING=discard -Utest_removed
  WORKING_DIRECTORY "${work}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" -C "${helper}" ${configure} --log-level=DEBUG
  OUTPUT_VARIABLE log
  COMMAND_ERROR_IS_FATAL ANY
)
if(NOT log MATCHES "Shuttle: using WORKSPACE for Demo" OR NOT log MATCHES "Shuttle: Demo MATERIALIZE")
  message(FATAL_ERROR "Missing provider diagnostics in ${log}")
endif()
if(NOT log MATCHES "registered Demo with target Demo::Demo" OR NOT log MATCHES "reusing target Demo::Demo")
  message(FATAL_ERROR "Missing target or component diagnostics in ${log}")
endif()
if(NOT log MATCHES "requires missing target Demo::Demo::missing" OR NOT log MATCHES "extra is optional and has no target")
  message(FATAL_ERROR "Expected required and optional component diagnostics in ${log}")
endif()
execute_process(COMMAND "${CMAKE_COMMAND}" ${configure} COMMAND_ERROR_IS_FATAL ANY)

# With only the provider hook, distinguish an unsuccessful native probe
# from a request that never tried the installed package.
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" -S "${repo}/test/common/installed" -B "${work}/fallback" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" -Dfixture_case=Fallback
    --log-level=VERBOSE
  OUTPUT_VARIABLE log
  COMMAND_ERROR_IS_FATAL ANY
)
if(NOT log MATCHES "installed config for ShuttleNative, falling back to source" OR log MATCHES "created redirect")
  message(FATAL_ERROR "Unexpected verbose fallback diagnostics in ${log}")
endif()

# An explicit workspace wins over the nearby manifest. It can also be a
# different version of the schema.
file(WRITE "${root}/app/workspace.json" [[{"schema_version":1}]])
file(COPY "${helper}" "${repo}/cmake" DESTINATION "${work}/relocated")
execute_process(
  COMMAND "${CMAKE_COMMAND}" -C "${work}/relocated/shuttle.cmake" ${configure} "-DSHUTTLE_WORKSPACE=${root}"
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE "${root}/app/workspace.json")
execute_process(COMMAND ${cli} plan -DSHUTTLE_OFFLINE=ON WORKING_DIRECTORY "${root}/app" OUTPUT_VARIABLE log ERROR_VARIABLE plan COMMAND_ERROR_IS_FATAL ANY)
if(log MATCHES "Shuttle:")
  message(FATAL_ERROR "Unexpected default diagnostics in ${log}")
endif()
string(JSON manifest GET "${plan}" packages Demo declared_in)
if(NOT manifest STREQUAL "workspace.jsonc")
  message(FATAL_ERROR "Unexpected plan ${plan}")
endif()
foreach(level IN ITEMS VERBOSE DEBUG)
  execute_process(
    COMMAND ${cli} plan "--log-level=${level}" -DSHUTTLE_OFFLINE=ON
    WORKING_DIRECTORY "${root}/app"
    OUTPUT_VARIABLE log
    ERROR_VARIABLE result
    COMMAND_ERROR_IS_FATAL ANY
  )
  if(NOT result STREQUAL plan OR NOT log MATCHES "Shuttle: loading manifest")
    message(FATAL_ERROR "Unexpected ${level} plan or diagnostics: ${result} ${log}")
  endif()
  if(level STREQUAL "DEBUG")
    if(NOT log MATCHES "Shuttle: Demo SELECTED .*candidate\\[0\\]" OR NOT log MATCHES "Shuttle: offline mode enabled")
      message(FATAL_ERROR "Missing candidate or mode diagnostics in ${log}")
    endif()
  elseif(log MATCHES "Demo SELECTED|offline mode enabled")
    message(FATAL_ERROR "Unexpected debug details in ${log}")
  endif()
endforeach()
foreach(
  action
  IN
  ITEMS lock verify update prefetch "cache status" "cache verify" "cache repair"
)
  string(REPLACE " " ";" args "${action}")
  execute_process(COMMAND ${cli} ${args} WORKING_DIRECTORY "${root}/app" COMMAND_ERROR_IS_FATAL ANY)
endforeach()
if(NOT EXISTS "${root}/workspace.lock.json")
  message(FATAL_ERROR "Missing lock at workspace root")
endif()
execute_process(
  COMMAND ${cli} bundle "-DSHUTTLE_BUNDLE=${work}/example.tar" "-DSHUTTLE_BUNDLE_INPUTS=lib;app"
  WORKING_DIRECTORY "${root}/app"
  COMMAND_ERROR_IS_FATAL ANY
)
if(NOT EXISTS "${work}/example.tar.sha256")
  message(FATAL_ERROR "Missing bundle digest")
endif()

function(expect_cli_failure directory reason)
  execute_process(COMMAND ${cli} ${ARGN} WORKING_DIRECTORY "${directory}" RESULT_VARIABLE result ERROR_VARIABLE log)
  string(REGEX REPLACE "[ \t\r\n]+" " " log "${log}")
  if(result EQUAL 0 OR NOT log MATCHES "${reason}")
    message(FATAL_ERROR "Expected ${reason} in ${log}")
  endif()
endfunction()
expect_cli_failure("${root}/app" "lock already exists" lock)
expect_cli_failure("${root}/app" "unknown command" typo)
expect_cli_failure("${work}" "--version takes no arguments" --version --typo)
expect_cli_failure("${root}/app" "expected -DNAME=value" plan --typo)
expect_cli_failure("${root}/app" "no workspace.json" configure ${configure} "-DSHUTTLE_WORKSPACE=${root}/lib")

set(init_dir "${work}/init project")
set(project_file "cmake_minimum_required(VERSION 3.24)\nproject(Existing LANGUAGES NONE)\n")
file(WRITE "${init_dir}/CMakeLists.txt" "${project_file}")
execute_process(COMMAND ${cli} init WORKING_DIRECTORY "${init_dir}" ERROR_VARIABLE log COMMAND_ERROR_IS_FATAL ANY)
if(NOT log MATCHES "shuttle configure -B build")
  message(FATAL_ERROR "Missing configure command in ${log}")
endif()
file(GLOB files RELATIVE "${init_dir}" "${init_dir}/*")
file(READ "${init_dir}/CMakeLists.txt" project_after)
if(NOT files STREQUAL "CMakeLists.txt;workspace.json" OR NOT project_after STREQUAL project_file)
  message(FATAL_ERROR "Expected init to create only workspace.json")
endif()
file(READ "${init_dir}/workspace.json" manifest)
string(JSON schema_hint ERROR_VARIABLE schema_error GET "${manifest}" "$schema")
if(schema_error OR NOT schema_hint STREQUAL "https://yaito3014.github.io/shuttle/latest/workspace-v2.json")
  message(FATAL_ERROR "Expected the latest workspace v2 schema URL in ${manifest}")
endif()
string(JSON schema_type TYPE "${manifest}" schema_version)
string(JSON schema_version GET "${manifest}" schema_version)
string(JSON dependencies_type TYPE "${manifest}" dependencies)
string(JSON dependencies_count LENGTH "${manifest}" dependencies)
if(NOT schema_type STREQUAL "NUMBER" OR NOT schema_version EQUAL 2 OR NOT dependencies_type STREQUAL "OBJECT" OR NOT dependencies_count EQUAL 0)
  message(FATAL_ERROR "Expected an empty schema v2 workspace, got ${manifest}")
endif()
execute_process(COMMAND ${cli} plan WORKING_DIRECTORY "${init_dir}" COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND ${cli} configure -B build WORKING_DIRECTORY "${init_dir}" COMMAND_ERROR_IS_FATAL ANY)

set(existing_manifest "{\n  \"schema_version\": 1\n}\n")
file(WRITE "${init_dir}/workspace.json" "${existing_manifest}")
expect_cli_failure("${init_dir}" "workspace\\.json already exists" init)
file(READ "${init_dir}/workspace.json" manifest)
if(NOT manifest STREQUAL existing_manifest)
  message(FATAL_ERROR "Expected init to preserve workspace.json")
endif()

file(RENAME "${init_dir}/workspace.json" "${init_dir}/workspace.jsonc")
expect_cli_failure("${init_dir}" "workspace\\.jsonc already exists" init)
file(READ "${init_dir}/workspace.jsonc" manifest)
if(EXISTS "${init_dir}/workspace.json" OR NOT manifest STREQUAL existing_manifest)
  message(FATAL_ERROR "Expected init to preserve workspace.jsonc as the sole manifest")
endif()

file(REMOVE "${init_dir}/workspace.jsonc")
expect_cli_failure("${init_dir}" "init takes no arguments" init --typo)
if(EXISTS "${init_dir}/workspace.json")
  message(FATAL_ERROR "Init with invalid arguments created a manifest")
endif()

# A build tree configured through the helper keeps requiring a workspace.
set(stale_build "${work}/stale build")
execute_process(
  COMMAND "${CMAKE_COMMAND}" -C "${helper}" -S "${init_dir}" -B "${stale_build}"
  RESULT_VARIABLE result
  OUTPUT_QUIET
  ERROR_QUIET
)
if(result EQUAL 0)
  message(FATAL_ERROR "Expected the helper to require a workspace")
endif()
execute_process(
  COMMAND "${CMAKE_COMMAND}" -S "${init_dir}" -B "${stale_build}" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  RESULT_VARIABLE result
  OUTPUT_QUIET
  ERROR_VARIABLE log
)
string(FIND "${log}" "SHUTTLE_AUTO_WORKSPACE=ON" setting)
string(FIND "${log}" "cmake -USHUTTLE_AUTO_WORKSPACE \"${stale_build}\"" remedy)
if(result EQUAL 0 OR setting EQUAL -1 OR remedy EQUAL -1)
  message(FATAL_ERROR "Expected the workspace requirement and its remedy in ${log}")
endif()
execute_process(COMMAND "${CMAKE_COMMAND}" -USHUTTLE_AUTO_WORKSPACE "${stale_build}" COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND ${cli} plan WORKING_DIRECTORY "${init_dir}" RESULT_VARIABLE result OUTPUT_QUIET ERROR_VARIABLE log)
if(result EQUAL 0 OR NOT log MATCHES "no workspace.json" OR log MATCHES "SHUTTLE_AUTO_WORKSPACE")
  message(FATAL_ERROR "Expected no build tree advice from plan in ${log}")
endif()
file(REMOVE_RECURSE "${work}")
