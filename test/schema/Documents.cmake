include("${CMAKE_CURRENT_LIST_DIR}/../common/ValidateDocument.cmake")

function(invalid_v2 spec reason)
  file(WRITE "${root}/workspace.json" "${spec}")
  validate_document(workspace-v2 "${root}/workspace.json" FALSE)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" -DSHUTTLE_ACTION=PLAN -DSHUTTLE_OFFLINE=ON -P "${repo}/cmake/ShuttleTool.cmake"
    RESULT_VARIABLE rc
    ERROR_VARIABLE log
  )
  string(REGEX REPLACE "[ \r\n]+" " " log "${log}")
  if(rc EQUAL 0 OR NOT log MATCHES "${reason}")
    message(FATAL_ERROR "Expected ${reason} in ${log}")
  endif()
endfunction()
invalid_v2([[{"schema_version":2,"dependencies":[]}]] "must be a JSON OBJECT")
invalid_v2([[{"schema_version":2,"packages":{}}]] "unknown section")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[]}}}]] "source candidate")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"installed"}]}}}]] "source candidate")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"local","path":".","target":"invalid"}]}}}]] "candidate field")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"git","repository":"r","revision":"main"}]}}}]] "full Git commit")
foreach(
  selector
  IN
  ITEMS
    [["tag":"v1","branch":"main"]]
    [["revision":"1234567890123456789012345678901234567890","tag":"v2"]]
    [["branch":"feature/../bad"]]
    [["tag":"v*"]]
    [["tag":"v1^{}"]]
    [["branch":"refs/heads/main"]]
    [["branch":"broken.lock"]]
    [["tag":true]]
)
  set(document [[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"git","repository":"r",@selector@}]}}}]])
  string(CONFIGURE "${document}" document @ONLY)
  invalid_v2("${document}" "exactly one|invalid Git|JSON STRING")
endforeach()
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"git","repository":"r"}]}}}]] "exactly one")
file(WRITE "${root}/workspace.json" [[{"schema_version":1,"dependencies":{"Demo":{"source":{"kind":"git","repository":"r","tag":"v1.0"}}}}]])
validate_document(workspace-v1 "${root}/workspace.json" TRUE)
execute_process(
  COMMAND "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" -DSHUTTLE_ACTION=PLAN -DSHUTTLE_OFFLINE=ON -P "${repo}/cmake/ShuttleTool.cmake"
  ERROR_VARIABLE git_plan
  COMMAND_ERROR_IS_FATAL ANY
)
string(JSON git_ref GET "${git_plan}" packages Demo ref)
if(NOT git_ref STREQUAL "refs/tags/v1.0")
  message(FATAL_ERROR "Missing v1 Git ref")
endif()
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"local","path":"."},{"kind":"local","path":"."}]}}}]] "duplicate candidate")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"components":[],"candidates":[{"kind":"local","path":"."}]}}}]] "JSON OBJECT")
foreach(
  invalid
  IN
  ITEMS
    [[{}]]
    [=[[]]=]
    [[{"SHUTTLE_OFFLINE":true}]]
    [[{"CMAKE_VERSION":[]}]]
    [[{"CMAKE_VERSION":{"any":[true]}}]]
    [[{"CMAKE_VERSION":{"lt":"11"}}]]
    [[{"CMAKE_VERSION":{"version_gt":"v2"}}]]
    [[{"CMAKE_VERSION":{"defined":1}}]]
    [[{"CMAKE_VERSION":{"not_in":[null]}}]]
    [[{"CMAKE_VERSION":[{"nested":true}]}]]
    [[{"ENV{HOME}":true}]]
    [=[[{"CMAKE_VERSION":true},{"CMAKE_VERSION":{"bad":1}}]]=]
)
  set(doc [[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"local","path":".","when":@invalid@}]}}}]])
  string(CONFIGURE "${doc}" doc @ONLY)
  invalid_v2("${doc}" "when")
endforeach()
validate_document(workspace-v2 "${repo}/example/conditional_candidates/workspace.json" TRUE)
invalid_v2([[{"schema_version":2,"registries":{"a":{"plugin":"../bad"}}}]] "invalid plugin name")
invalid_v2([[{"schema_version":2,"registries":{"a":{"plugin":"stub","url":"file:///unused"}}}]] "invalid registry plugin fields")
invalid_v2([[{"schema_version":2,"backends":{"stub":[]}}]] "JSON OBJECT")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"backend","backend":"a","request":"not an object"}]}}}]] "JSON OBJECT")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"backend","backend":"a","request":{},"path":"."}]}}}]] "backend candidate field")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"backend","backend":"a","request":{}},{"kind":"installed"}]}}}]] "installed probe")
function(check_backend_hints valid backend settings request)
  set(document [[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"backend","backend":"@backend@","request":@request@}]}}}]])
  string(CONFIGURE "${document}" document @ONLY)
  file(WRITE "${root}/backend-registry.json" "${document}")
  validate_document(registry-v2 "${root}/backend-registry.json" ${valid})
  string(JSON document SET "${document}" backends "{\"${backend}\":${settings}}")
  file(WRITE "${root}/backend-workspace.json" "${document}")
  validate_document(workspace-v2 "${root}/backend-workspace.json" ${valid})
endfunction()
check_backend_hints(TRUE conan [[{"host_profile":"gcc","build_profile":"default"}]] [[{"reference":"fmt/11.2.0"}]])
check_backend_hints(TRUE conan [[{"conanfile":"conanfile.txt"}]] [[{"package":"fmt"}]])
check_backend_hints(TRUE vcpkg [[{"triplet":"x64-linux","host_triplet":"x64-linux","manifest":"vcpkg.json"}]] [[{"port":"fmt","features":["extra"]}]])
# Plugins release separately from the schema, so it must accept fields it does not know.
check_backend_hints(TRUE conan [[{"future":1}]] [[{"future":1}]])
check_backend_hints(TRUE vcpkg [[{"future":1}]] [[{"future":1}]])
check_backend_hints(TRUE custom [[{"triplet":1,"conanfile":1}]] [[{"port":1,"reference":1}]])
foreach(request IN ITEMS [[{"reference":1}]] [[{"package":1}]])
  check_backend_hints(FALSE conan "{}" "${request}")
endforeach()
foreach(request IN ITEMS [[{"port":1}]] [[{"features":"extra"}]] [[{"features":[1]}]])
  check_backend_hints(FALSE vcpkg "{}" "${request}")
endforeach()
foreach(
  setting
  IN
  ITEMS conan.host_profile conan.build_profile conan.conanfile vcpkg.triplet vcpkg.host_triplet vcpkg.manifest
)
  string(REPLACE "." ";" setting "${setting}")
  list(POP_FRONT setting backend)
  file(WRITE "${root}/backend-setting.json" "{\"schema_version\":2,\"backends\":{\"${backend}\":{\"${setting}\":1}}}")
  validate_document(workspace-v2 "${root}/backend-setting.json" FALSE)
endforeach()
set(fallback_options "${root}/fallback-options.json")
file(
  WRITE "${fallback_options}"
  [[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"installed"},{"kind":"local","path":".","options":["ENABLE_A=ON"]}]}}}]]
)
validate_document(workspace-v2 "${fallback_options}" TRUE)
validate_document(registry-v2 "${fallback_options}" TRUE)

file(WRITE "${root}/CMakeLists.txt" "")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"requires":{"A":"{}"},"candidates":[{"kind":"local","path":"."}]}}}]] "JSON OBJECT")
set(lock "${root}/workspace.lock.json")
set(tool "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${src}" "-DSHUTTLE_SOURCE_LOCK=${lock}" -DSHUTTLE_OFFLINE=ON)
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=CREATE -P "${repo}/cmake/ShuttleTool.cmake" COMMAND_ERROR_IS_FATAL ANY)
file(READ "${lock}" json)
string(JSON json SET "${json}" "$schema" [["lock-v1.schema.json"]])
file(WRITE "${lock}" "${json}")
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=VERIFY -P "${repo}/cmake/ShuttleTool.cmake" COMMAND_ERROR_IS_FATAL ANY)

execute_process(
  COMMAND ${tool} -DSHUTTLE_ACTION=VERIFY -DSHUTTLE_ALLOW_OVERRIDES=ON "-DSHUTTLE_SOURCE_DIR_ShuttleNative=${src}/lib" -P "${repo}/cmake/ShuttleTool.cmake"
  COMMAND_ERROR_IS_FATAL ANY
)
validate_document(lock-v1 "${lock}" TRUE)
validate_document(graph-v1 "${graph}" TRUE)
validate_document(workspace-v2 "${src}/workspace.json" TRUE)
validate_document(registry-v2 "${src}/registry.json" TRUE)
validate_document(workspace-v2 "${workspace}/workspace.json" TRUE)
validate_document(workspace-v1 "${repo}/example/use_provider/workspace.json" TRUE)
validate_document(workspace-v1 "${repo}/example/use_provider/viewer/dependencies.json" TRUE)
file(WRITE "${root}/registry.json" [[{"schema_version":1,"candidates":{"A":{"versions":{"1":{"path":"."}}}}}]])
validate_document(registry-v1 "${root}/registry.json" TRUE)

# A nested entry discovers the closer JSONC workspace even with workspace.json above it.
set(child "${root}/child")
file(
  WRITE "${child}/workspace.jsonc"
  [[{
  "$schema": "https://example.invalid/workspace-v2.schema.json",
  "schema_version": 2, // Include a v1 manifest
  "includes": ["packages.jsonc"]
}]]
)
file(
  WRITE "${child}/packages.jsonc"
  [[{
  "schema_version": 1,
  "packages": { /* local library */ "Local": {"path": "lib"} }
}]]
)
file(WRITE "${child}/lib/CMakeLists.txt" "add_library(local INTERFACE)\nadd_library(Local::Local ALIAS local)\n")
file(
  WRITE "${child}/app/CMakeLists.txt"
  [[cmake_minimum_required(VERSION 3.24)
project(Comments LANGUAGES NONE)
find_package(Local REQUIRED)
]]
)
validate_document(workspace-v2 "${child}/workspace.jsonc" TRUE)
validate_document(workspace-v1 "${child}/packages.jsonc" TRUE)
execute_process(
  COMMAND "${CMAKE_COMMAND}" -S "${child}/app" -B "${root}/nested" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" -DSHUTTLE_OFFLINE=ON
  COMMAND_ERROR_IS_FATAL ANY
)
set(tool "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${child}" -DSHUTTLE_OFFLINE=ON)
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=CREATE -P "${repo}/cmake/ShuttleTool.cmake" COMMAND_ERROR_IS_FATAL ANY)
validate_document(lock-v1 "${child}/workspace.lock.json" TRUE)
file(WRITE "${child}/workspace.json" [[{"schema_version":1}]])
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=PLAN -P "${repo}/cmake/ShuttleTool.cmake" RESULT_VARIABLE rc ERROR_VARIABLE log)
if(rc EQUAL 0 OR NOT log MATCHES "ambiguous workspace")
  message(FATAL_ERROR "Expected conflicting workspace names in ${log}")
endif()

# A v1 workspace can consume a v2 JSONC URL registry offline after prefetch.
set(uri "file://${root}")
if(WIN32)
  set(uri "file:///${root}")
endif()
file(WRITE "${root}/api.h" "#define API_VERSION 1\n")
file(SHA256 "${root}/api.h" hash)
set(
  registry
  [[{"schema_version":2,"dependencies":{"Api":{"candidates":[
  // Keep the URL intact when handling comments.
  {"kind":"header","url":"@uri@/api.h","sha256":"@hash@","header":"api.h","version":"1.0"}
]}}}]]
)
string(CONFIGURE "${registry}" registry @ONLY)
file(WRITE "${root}/index.jsonc" "${registry}")
validate_document(registry-v2 "${root}/index.jsonc" TRUE)
file(SHA256 "${root}/index.jsonc" hash)
set(doc [[{"schema_version":1,"registries":{"api":{"url":"@uri@/index.jsonc","sha256":"@hash@"}}}]])
string(CONFIGURE "${doc}" doc @ONLY)
file(WRITE "${root}/workspace.json" "${doc}")
validate_document(workspace-v1 "${root}/workspace.json" TRUE)
set(tool "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" "-DSHUTTLE_CACHE_DIR=${root}/cache")
foreach(action IN ITEMS UPDATE PREFETCH VERIFY_CACHE)
  if(action STREQUAL "VERIFY_CACHE")
    file(REMOVE "${root}/index.jsonc" "${root}/api.h")
  endif()
  execute_process(COMMAND ${tool} "-DSHUTTLE_ACTION=${action}" -P "${repo}/cmake/ShuttleTool.cmake" COMMAND_ERROR_IS_FATAL ANY)
endforeach()
validate_document(lock-v1 "${lock}" TRUE)
