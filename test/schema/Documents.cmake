# These cases run under CTest with CMake alone. CI also checks the same
# documents against the published schemas with an external draft validator.
function(validate_document schema path success)
  if(NOT validator)
    return()
  endif()
  execute_process(
    COMMAND "${validator}" --schemafile "${repo}/schemas/${schema}.schema.json" "${path}"
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE log
    ERROR_VARIABLE errors
  )
  if((success AND NOT rc EQUAL 0) OR (NOT success AND NOT rc EQUAL 1))
    message(FATAL_ERROR "Schema validation of ${path} failed expectations (${rc}) ${log} ${errors}")
  endif()
endfunction()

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
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"candidates":[{"kind":"local","path":"."},{"kind":"local","path":"."}]}}}]] "duplicate candidate")
invalid_v2([[{"schema_version":2,"dependencies":{"A":{"components":[],"candidates":[{"kind":"local","path":"."}]}}}]] "JSON OBJECT")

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
validate_document(lock-v1 "${repo}/test/upgrade/workspace.lock.json" TRUE)
file(WRITE "${root}/registry.json" [[{"schema_version":1,"candidates":{"A":{"versions":{"1":{"path":"."}}}}}]])
validate_document(registry-v1 "${root}/registry.json" TRUE)

# A v1 workspace can consume a v2 URL registry offline after prefetch.
set(uri "file://${root}")
if(WIN32)
  set(uri "file:///${root}")
endif()
file(WRITE "${root}/api.h" "#define API_VERSION 1\n")
file(SHA256 "${root}/api.h" hash)
set(
  registry
  [[{"schema_version":2,"dependencies":{"Api":{"candidates":[
  {"kind":"header","url":"@uri@/api.h","sha256":"@hash@","header":"api.h","version":"1.0"}
]}}}]]
)
string(CONFIGURE "${registry}" registry @ONLY)
file(WRITE "${root}/index.json" "${registry}")
validate_document(registry-v2 "${root}/index.json" TRUE)
file(SHA256 "${root}/index.json" hash)
set(doc [[{"schema_version":1,"registries":{"api":{"url":"@uri@/index.json","sha256":"@hash@"}}}]])
string(CONFIGURE "${doc}" doc @ONLY)
file(WRITE "${root}/workspace.json" "${doc}")
validate_document(workspace-v1 "${root}/workspace.json" TRUE)
set(tool "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" "-DSHUTTLE_CACHE_DIR=${root}/cache")
foreach(action IN ITEMS UPDATE PREFETCH VERIFY_CACHE)
  if(action STREQUAL "VERIFY_CACHE")
    file(REMOVE "${root}/index.json" "${root}/api.h")
  endif()
  execute_process(COMMAND ${tool} "-DSHUTTLE_ACTION=${action}" -P "${repo}/cmake/ShuttleTool.cmake" COMMAND_ERROR_IS_FATAL ANY)
endforeach()
validate_document(lock-v1 "${lock}" TRUE)
