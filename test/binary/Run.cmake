cmake_minimum_required(VERSION 3.24)
include("${repo}/cmake/Shuttle.cmake")
set(
  spec
  NAME
  Demo
  SOURCE_ID
  rev1
  CONFIG
  Debug
)
shuttle_binary_key(key ${spec} VARIANT abi1)
shuttle_binary_key(other ${spec} VARIANT abi2)
set(BUILD_SHARED_LIBS ON)
shuttle_binary_key(shared ${spec} VARIANT abi1)
if(key STREQUAL other OR key STREQUAL shared)
  message(FATAL_ERROR "Binary key collision")
endif()

if(DEFINED failure)
  shuttle_restore_binary(CACHE "${cache}" KEY "${requested}" PREFIX "${dest}" SHA256 "${expected}")
  message(FATAL_ERROR "Unexpected restore")
endif()
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/binary-${nonce}")
set(cache "${root}/cache")
set(dest "${root}/clean")
set(prefix "${root}/installed")
file(WRITE "${prefix}/hello" "world")
set(args CACHE "${cache}" KEY "${key}")
shuttle_publish_binary(hash ${args} PREFIX "${prefix}")
shuttle_publish_binary(repeat ${args} PREFIX "${prefix}")
function(reject message requested expected)
  execute_process(
    COMMAND
      "${CMAKE_COMMAND}" "-Drepo=${repo}" "-Dcache=${cache}" "-Drequested=${requested}" "-Dexpected=${expected}" "-Ddest=${dest}" -Dfailure=ON -P
      "${CMAKE_CURRENT_LIST_FILE}"
    RESULT_VARIABLE rc
    ERROR_VARIABLE log
  )
  if(rc EQUAL 0 OR NOT log MATCHES "${message}" OR EXISTS "${dest}")
    message(FATAL_ERROR "Expected ${message} in ${log}")
  endif()
endfunction()
reject("missing binary entry" "${other}" "${hash}")
reject("trusted binary checksum mismatch" "${key}" "wrong")
file(WRITE "${cache}/${key}/prefix/hello" "damage")
reject("binary checksum mismatch" "${key}" "${hash}")
file(WRITE "${cache}/${key}/prefix/hello" "world")
set(SHUTTLE_CACHE_READ_ONLY ON)
shuttle_restore_binary(${args} PREFIX "${dest}" SHA256 "${hash}")
file(READ "${dest}/hello" restored)
if(NOT restored STREQUAL "world" OR NOT hash STREQUAL repeat)
  message(FATAL_ERROR "Incorrect restored tree")
endif()
file(REMOVE_RECURSE "${root}")
