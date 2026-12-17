cmake_minimum_required(VERSION 3.24)
include("${repo}/cmake/Shuttle.cmake")
if(DEFINED bad_url)
  shuttle_import_registry(URL "${bad_url};${bad_url}" SHA256 "${pin}")
  message(FATAL_ERROR "Invalid URL accepted")
endif()
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/catalog-${nonce}")
set(CMAKE_PREFIX_PATH "${root}/prefix")
set(dir "${CMAKE_PREFIX_PATH}/share/shuttle/registries")
file(WRITE "${dir}/local/CMakeLists.txt" "add_library(local INTERFACE)\nadd_library(Local::Local ALIAS local)\n")
file(
  WRITE "${dir}/demo.json"
  [[{"$schema":"registry-v1.schema.json","schema_version":1,"candidates":{
"Local":{"versions":{"1":{"path":"local"}}},
"FILE":{"versions":{"1":{"path":"local"}}},
"Ignored":{"versions":{"1":{"path":"absent"}}}
}}]]
)
file(WRITE "${root}/shadow/demo.json" "invalid")
list(PREPEND CMAKE_PREFIX_PATH "${root}/shadow")
shuttle_find_registry(index demo)
if(NOT index STREQUAL "${dir}/demo.json")
  message(FATAL_ERROR "Unexpected registry path ${index}")
endif()
file(RENAME "${dir}/demo.json" "${dir}/demo.jsonc")
file(APPEND "${dir}/demo.jsonc" "\n// Local registry\n")
shuttle_find_registry(index demo)
shuttle_import_registry(FILE "${index}" PACKAGES Local)
shuttle_select_candidates()
shuttle_source_lock(lock)
string(JSON n LENGTH "${lock}" sources)
string(JSON digest GET "${lock}" sources Local catalog)
file(SHA256 "${index}" actual)
if(NOT n EQUAL 1 OR NOT digest STREQUAL actual)
  message(FATAL_ERROR "Registry selection or provenance missing")
endif()
set(uri "file://${root}")
if(WIN32)
  set(uri "file:///${root}")
endif()
file(WRITE "${root}/sample.h" "demo")
file(SHA256 "${root}/sample.h" pin)
set(
  json
  [[{"schema_version":1,"candidates":{"Sample":{"versions":{"2.1":{
"source":{"kind":"header","header":"sample.h","url":"@uri@/sample.h","sha256":"@pin@"}
}}}}}]]
)
string(CONFIGURE "${json}" json @ONLY)
file(WRITE "${root}/index.json" "${json}")
file(SHA256 "${root}/index.json" hash)
set(
  workspace
  [[{"schema_version":1,"registries":{
  "local":{"path":"prefix/share/shuttle/registries/demo.jsonc","packages":["Local","FILE"]},
  "external":{"url":"@uri@/index.json","sha256":"@hash@"}
}}]]
)
string(CONFIGURE "${workspace}" workspace @ONLY)
file(WRITE "${root}/workspace.jsonc" "/* Bundle root */\n${workspace}")
function(catalog_tool action failure)
  execute_process(
    COMMAND
      "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" "-DSHUTTLE_CACHE_DIR=${root}/cache" "-DSHUTTLE_ACTION=${action}" ${ARGN} -P
      "${repo}/cmake/ShuttleTool.cmake"
    RESULT_VARIABLE rc
    ERROR_VARIABLE log
  )
  if(failure)
    if(rc EQUAL 0 OR NOT log MATCHES "${failure}")
      message(FATAL_ERROR "Expected ${failure} in ${log}")
    endif()
  elseif(NOT rc EQUAL 0)
    message(FATAL_ERROR "${log}")
  endif()
endfunction()
execute_process(
  COMMAND "${CMAKE_COMMAND}" "-Drepo=${repo}" "-Dbad_url=${uri}/index.json" "-Dpin=${hash}" "-DSHUTTLE_CACHE_DIR=${root}/cache" -P "${CMAKE_CURRENT_LIST_FILE}"
  RESULT_VARIABLE rc
  ERROR_VARIABLE log
)
if(rc EQUAL 0 OR NOT log MATCHES "credential-free")
  message(FATAL_ERROR "Expected invalid registry URL in ${log}")
endif()
catalog_tool(PLAN "missing or corrupt" -DSHUTTLE_OFFLINE=ON)
catalog_tool(PLAN "missing or corrupt" -DSHUTTLE_CACHE_READ_ONLY=ON)
file(APPEND "${root}/index.json" " ")
catalog_tool(CREATE "HASH mismatch")
file(WRITE "${root}/index.json" "${json}")
catalog_tool(CREATE "")
file(READ "${index}" before)
file(APPEND "${index}" " ")
catalog_tool(VERIFY "source lock schema")
file(WRITE "${index}" "${before}")
if(UNIX)
  file(RENAME "${index}" "${dir}/real.json")
  file(CREATE_LINK "real.json" "${index}" SYMBOLIC)
  catalog_tool(BUNDLE "symlinked registry" "-DSHUTTLE_BUNDLE=${root}/invalid.tar" -DSHUTTLE_BUNDLE_INPUTS=workspace.jsonc)
  file(REMOVE "${index}")
  file(RENAME "${dir}/real.json" "${index}")
endif()
catalog_tool(PREFETCH "")
file(REMOVE "${root}/sample.h" "${root}/index.json")
catalog_tool(VERIFY_CACHE "")
file(
  WRITE "${dir}/local/app/CMakeLists.txt"
  [[cmake_minimum_required(VERSION 3.24)
project(UsingCatalog LANGUAGES NONE)
find_package(Sample 2.1 EXACT REQUIRED)
find_package(Local REQUIRED)
if(NOT TARGET Sample::Sample OR NOT TARGET Local::Local)
  message(FATAL_ERROR "Missing catalog targets")
endif()
]]
)
catalog_tool(BUNDLE "" -DSHUTTLE_OFFLINE=ON "-DSHUTTLE_BUNDLE=${root}/export.tar" "-DSHUTTLE_BUNDLE_INPUTS=prefix/share/shuttle/registries/local")
file(STRINGS "${root}/export.tar.sha256" bundle_hash)
set(dest "${root}/restored")
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" "-DSHUTTLE_BUNDLE=${root}/export.tar" "-DSHUTTLE_DESTINATION=${dest}" "-DSHUTTLE_BUNDLE_SHA256=${bundle_hash}" -P
    "${repo}/cmake/ShuttleImport.cmake"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" -S "${dest}/workspace/prefix/share/shuttle/registries/local/app" -B "${root}/consumer"
    "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${dest}/provider/ShuttleProvider.cmake" "-DSHUTTLE_WORKSPACE=${dest}/workspace" "-DSHUTTLE_CACHE_DIR=${dest}/cache"
    -DSHUTTLE_OFFLINE=ON
  COMMAND_ERROR_IS_FATAL ANY
)
file(APPEND "${root}/cache/registries/${hash}.json" " ")
catalog_tool(VERIFY_CACHE "missing or corrupt")
file(REMOVE_RECURSE "${root}")
