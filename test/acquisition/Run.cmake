cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/acquisition-${nonce}")
file(MAKE_DIRECTORY "${root}/first" "${root}/last")
set(uri "file://${root}")
if(WIN32)
  set(uri "file:///${root}")
endif()
string(SHA256 sha "original")
file(WRITE "${root}/first/${sha}" "corrupt")
file(WRITE "${root}/last/${sha}" "original")
file(
  WRITE "${root}/workspace.json"
  "{
  \"schema_version\":1,\"dependencies\":{\"One\":{
  \"source\":{\"kind\":\"header\",\"header\":\"one.h\",\"url\":\"${uri}/missing\",\"sha256\":\"${sha}\"}}}}"
)
function(tool action failure)
  execute_process(
    COMMAND
      "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" "-DSHUTTLE_ACTION=${action}" "-DSHUTTLE_CACHE_DIR=${root}/cache"
      "-DSHUTTLE_MIRRORS=${uri}/missing;${uri}/first;${uri}/last" -DCMAKE_DISABLE_FIND_PACKAGE_Git=ON ${ARGN} -P "${repo}/cmake/ShuttleTool.cmake"
    RESULT_VARIABLE rc
    ERROR_VARIABLE log
  )
  if(failure)
    if(rc EQUAL 0 OR NOT log MATCHES "${failure}")
      message(FATAL_ERROR "Expected ${failure} in ${log}")
    endif()
  elseif(NOT rc EQUAL 0)
    message(FATAL_ERROR "${action} failed ${log}")
  endif()
  set(report "${log}" PARENT_SCOPE)
endfunction()
tool(CREATE "")
tool(PREFETCH "HASH mismatch" "-DSHUTTLE_MIRROR=${uri}/first")
tool(PREFETCH "")
file(GLOB header "${root}/cache/sources/*/src/one.h")
file(READ "${header}" result)
if(NOT result STREQUAL "original")
  message(FATAL_ERROR "Unexpected content ${result}")
endif()
file(REMOVE_RECURSE "${root}")
