cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/conditions-${nonce}")
set(src "${CMAKE_CURRENT_LIST_DIR}")
set(tool "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${src}" "-DSHUTTLE_SOURCE_LOCK=${root}/sources.json" -DUSE_NATIVE=OFF)
set(script "${repo}/cmake/ShuttleTool.cmake")
file(MAKE_DIRECTORY "${root}")

include("${src}/../common/ValidateDocument.cmake")
validate_document(workspace-v2 "${src}/workspace.json" TRUE)
validate_document(registry-v2 "${src}/registry.json" TRUE)
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${src}" -DUSE_NATIVE=ON "-DSHUTTLE_SOURCE_LOCK=${root}/conditional.json" -DSHUTTLE_ACTION=CREATE -P "${script}"
  COMMAND_ERROR_IS_FATAL ANY
)
validate_document(lock-v1 "${root}/conditional.json" TRUE)

# Use names which also occur in the parser to check caller scope isolation.
include("${repo}/cmake/Shuttle.cmake")
function(check_when expected expr)
  set(name Linux)
  set(version 3.10)
  set(number 10)
  set(enabled OFF)
  set(text "10.0")
  string(CONCAT CACHE ON)
  string(CONCAT PARENT_SCOPE ON)
  set(inputs "{}")
  _shuttle_when(result inputs "{\"when\":${expr}}" "test")
  if(NOT result STREQUAL expected)
    message(FATAL_ERROR "Expected ${expected} for ${expr}, got ${result}")
  endif()
endfunction()
check_when(FALSE [[{"CACHE":false}]])
check_when(FALSE [[{"PARENT_SCOPE":false}]])
check_when(TRUE [[{"name":"Linux","enabled":false,"number":10}]])
check_when(FALSE [[{"name":"linux"}]])
check_when(TRUE [[{"name":["Linux","Windows"],"number":{"gt":9,"gte":10,"lte":10,"lt":11,"ne":0}}]])
check_when(FALSE [[{"number":{"lte":9,"lt":11}}]])
check_when(TRUE [[{"number":{"in":[9,10]},"enabled":{"not_in":[true]},"name":{"ne":"Darwin"}}]])
check_when(FALSE [[{"name":{"not_in":["Linux","Windows"]}}]])
check_when(TRUE [[{"version":{"version_gt":"3.9","version_gte":"3.10","version_lte":"3.10","version_lt":"4","version_eq":"3.10.0","version_ne":"3.1"}}]])
check_when(FALSE [[{"version":{"version_lt":"3.9"}}]])
check_when(TRUE [[{"text":{"eq":10}}]])
check_when(FALSE [[{"text":{"eq":"10"}}]])
check_when(TRUE [=[[{"name":"Windows"},{"version":"3.10","absent":{"defined":false}}]]=])
check_when(FALSE [[{"absent":{"defined":true,"ne":false}}]])

# Neither parser locals nor unrelated caller variables should affect the result.
function(unexpected_read)
  message(FATAL_ERROR "Read unrelated input ${ARGV0}")
endfunction()
set(unrelated sentinel)
variable_watch(unrelated unexpected_read)
set(name caller)
set(kind direct)
set(conditions ON CACHE STRING "Unrelated cache setting")
file(WRITE "${root}/CMakeLists.txt" "")
file(
  WRITE "${root}/registry.json"
  [[
  {"schema_version":2,"dependencies":{"Registered":{"candidates":[
    {"kind":"local","path":".","version":"1","when":{"kind":"direct","name":"caller"}}
  ]}}}
]]
)
shuttle_import_registry(FILE "${root}/registry.json")
shuttle_list_candidates(versions Registered)
if(NOT versions STREQUAL "1")
  message(FATAL_ERROR "Registry failed to use caller inputs")
endif()
file(
  WRITE "${root}/workspace.json"
  [[
  {"schema_version":2,"dependencies":{
    "Plain":{"candidates":[{"kind":"local","path":"."}]},
    "Scoped":{"candidates":[{"kind":"local","path":".","when":{"name":"caller"}}]}
  }}
]]
)
shuttle_load_workspace("${root}")
shuttle_source_lock(lock)
string(JSON field ERROR_VARIABLE absent TYPE "${lock}" sources Plain conditions)
if(NOT absent OR lock MATCHES "caller")
  message(FATAL_ERROR "Unexpected input data in lock ${lock}")
endif()

function(expect_condition_error reason)
  execute_process(COMMAND ${ARGN} RESULT_VARIABLE rc ERROR_VARIABLE error OUTPUT_QUIET)
  string(REGEX REPLACE "[ \r\n\t]+" " " error "${error}")
  if(rc EQUAL 0 OR NOT error MATCHES "${reason}")
    message(FATAL_ERROR "Expected ${reason} in ${error}")
  endif()
endfunction()

foreach(standard IN ITEMS default 11 14 20)
  set(flags "")
  set(version 2.0)
  if(NOT standard STREQUAL "default")
    set(flags "-DCMAKE_CXX_STANDARD=${standard}")
    if(standard GREATER_EQUAL 14)
      set(version 3.0)
    endif()
  endif()
  execute_process(
    COMMAND ${tool} ${flags} -DSHUTTLE_ACTION=PLAN --log-level=DEBUG -P "${script}"
    OUTPUT_VARIABLE log
    ERROR_VARIABLE plan
    COMMAND_ERROR_IS_FATAL ANY
  )
  string(JSON release GET "${plan}" packages Demo version)
  if(NOT release STREQUAL version OR NOT log MATCHES "Demo EXCLUDED")
    message(FATAL_ERROR "Unexpected plan for ${standard}: ${plan} ${log}")
  endif()
endforeach()
expect_condition_error(
  "is undefined"
  "${CMAKE_COMMAND}"
  "-DSHUTTLE_WORKSPACE=${src}"
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)
expect_condition_error(
  "no release Demo"
  ${tool}
  -DCMAKE_CXX_STANDARD=11
  -DSHUTTLE_PIN_Demo=3.0
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)
file(WRITE "${root}/workspace.json" [[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"local","path":".","when":{"USE_NATIVE":true}}]}}}]])
expect_condition_error(
  "no eligible source"
  ${tool}
  "-DSHUTTLE_WORKSPACE=${root}"
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)

# Changing a condition input invalidates locks even if the release is unchanged.
execute_process(
  COMMAND ${tool} -DCMAKE_CXX_STANDARD=17 -DSHUTTLE_ACTION=CREATE -P "${script}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND ${tool} -DCMAKE_CXX_STANDARD=17 -DSHUTTLE_ACTION=VERIFY -P "${script}"
  COMMAND_ERROR_IS_FATAL ANY
)
expect_condition_error(
  "condition inputs changed"
  ${tool}
  -DCMAKE_CXX_STANDARD=20
  -DSHUTTLE_ACTION=VERIFY
  -P
  "${script}"
)
set(
  configure
  "${CMAKE_COMMAND}"
  -S
  "${src}"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  -DSHUTTLE_AUTO_WORKSPACE=ON
)
set(graph "-DSHUTTLE_GRAPH_LOCK=${root}/graph.json")
execute_process(
  COMMAND ${configure} -B "${root}/source" -DUSE_NATIVE=OFF -Dexpected=3.0 -DCMAKE_CXX_STANDARD=17 ${graph} -DSHUTTLE_GRAPH_ACTION=CREATE
  COMMAND_ERROR_IS_FATAL ANY
)
expect_condition_error(
  "conditions.CMAKE_CXX_STANDARD"
  ${configure}
  -B
  "${root}/source"
  -DCMAKE_CXX_STANDARD=20
  ${graph}
)
set(native_profile -DUSE_NATIVE=YES -Dexpected=2.0 -DCMAKE_CXX_STANDARD=11)
execute_process(COMMAND ${configure} -B "${root}/native" ${native_profile} COMMAND_ERROR_IS_FATAL ANY)
execute_process(
  COMMAND ${configure} -B "${root}/fallback" ${native_profile} -Dnative_missing=ON
  COMMAND_ERROR_IS_FATAL ANY
)

file(
  WRITE "${root}/workspace.json"
  [[
  {"schema_version":2,"dependencies":{
    "Client":{"candidates":[{"kind":"local","path":"."}],"requires":{"Native":{"options":["LOCAL_ONLY=ON"]}}},
    "Native":{"candidates":[{"kind":"installed"},{"kind":"local","path":".","options":["LOCAL_ONLY=ON"]}]}
  }}
]]
)
expect_condition_error(
  "installed probe for Native excludes source options"
  "${CMAKE_COMMAND}"
  "-DSHUTTLE_WORKSPACE=${root}"
  -DSHUTTLE_ACTION=PLAN
  -P
  "${script}"
)

# Simulate the empty cache entry added by single-config generators after
# top-level includes have run. Reconfiguration must reproduce the lock.
file(
  WRITE "${root}/CMakeLists.txt"
  [[
  cmake_minimum_required(VERSION 3.24)
  project(Repeat LANGUAGES NONE)
  set(CMAKE_BUILD_TYPE "" CACHE STRING "Build type")
  shuttle_source_lock(lock)
  file(WRITE "${CMAKE_BINARY_DIR}/lock.json" "${lock}")
]]
)
file(
  WRITE "${root}/workspace.json"
  [[
  {"schema_version":2,"dependencies":{"Repeat":{"candidates":[
    {"kind":"local","path":".","version":"1","when":{"CMAKE_BUILD_TYPE":{"defined":false}}},
    {"kind":"local","path":".","version":"2","when":{"CMAKE_BUILD_TYPE":{"defined":true}}}
  ]}}}
]]
)
set(
  repeat
  "${CMAKE_COMMAND}"
  -S
  "${root}"
  -B
  "${root}/build"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  -DSHUTTLE_AUTO_WORKSPACE=ON
)
execute_process(COMMAND ${repeat} COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND ${repeat} "-DSHUTTLE_SOURCE_LOCK=${root}/build/lock.json" COMMAND_ERROR_IS_FATAL ANY)

# A previous configure can leave a compiler path in the cache even though
# the current project has not initialized its languages yet.
file(
  WRITE "${root}/workspace.json"
  [[
  {"schema_version":2,"dependencies":{"Compiler":{"candidates":[
    {"kind":"local","path":".","when":{"CMAKE_CXX_COMPILER":{"defined":true}}}
  ]}}}
]]
)
file(
  WRITE "${root}/CMakeLists.txt"
  [[
  cmake_minimum_required(VERSION 3.24)
  project(CompilerCheck LANGUAGES CXX)
  if(NOT SHUTTLE_AUTO_WORKSPACE)
    shuttle_load_workspace()
  endif()
]]
)
set(
  compiler_project
  "${CMAKE_COMMAND}"
  -S
  "${root}"
  -B
  "${root}/compiler"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
)
expect_condition_error("before language initialization" ${compiler_project} -DSHUTTLE_AUTO_WORKSPACE=ON)
execute_process(COMMAND ${compiler_project} -DSHUTTLE_AUTO_WORKSPACE=OFF COMMAND_ERROR_IS_FATAL ANY)
expect_condition_error("before language initialization" ${compiler_project} -DSHUTTLE_AUTO_WORKSPACE=ON)

# Offline import runs verification in its own CMake process.
execute_process(
  COMMAND ${tool} -DCMAKE_CXX_STANDARD=17 -DSHUTTLE_ACTION=BUNDLE "-DSHUTTLE_BUNDLE=${root}/demo.tar" -DSHUTTLE_BUNDLE_INPUTS=lib -P "${script}"
  COMMAND_ERROR_IS_FATAL ANY
)
file(STRINGS "${root}/demo.tar.sha256" sha)
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" "-DSHUTTLE_BUNDLE=${root}/demo.tar" "-DSHUTTLE_DESTINATION=${root}/restored" "-DSHUTTLE_BUNDLE_SHA256=${sha}" -DUSE_NATIVE=OFF
    -DCMAKE_CXX_STANDARD=17 -P "${repo}/cmake/ShuttleImport.cmake"
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${root}")
