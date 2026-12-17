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

if(publish)
  shuttle_publish_binary(unused CACHE "${cache}" KEY "${requested}" PREFIX "${publish}")
  message(FATAL_ERROR "Unexpected publication")
elseif(DEFINED failure)
  shuttle_restore_binary(CACHE "${cache}" KEY "${requested}" PREFIX "${dest}" SHA256 "${expected}")
  message(FATAL_ERROR "Unexpected restore")
endif()
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/binary-${nonce}")
set(cache "${root}/cache")
set(dest "${root}/clean")
set(prefix "${root}/installed")
file(WRITE "${prefix}/hello" "world")
file(WRITE "${prefix}/alias" "link:hello")
set(args CACHE "${cache}" KEY "${key}")
shuttle_publish_binary(hash ${args} PREFIX "${prefix}")
shuttle_publish_binary(repeat ${args} PREFIX "${prefix}")
function(binary_reject message requested expected)
  execute_process(
    COMMAND
      "${CMAKE_COMMAND}" "-Drepo=${repo}" "-Dcache=${cache}" "-Drequested=${requested}" "-Dexpected=${expected}" "-Ddest=${dest}" -Dfailure=ON ${ARGN} -P
      "${CMAKE_CURRENT_LIST_FILE}"
    RESULT_VARIABLE rc
    ERROR_VARIABLE log
  )
  if(rc EQUAL 0 OR NOT log MATCHES "${message}" OR EXISTS "${dest}")
    message(FATAL_ERROR "Expected ${message} in ${log}")
  endif()
endfunction()
binary_reject("missing binary entry" "${other}" "${hash}")
binary_reject("trusted binary checksum mismatch" "${key}" "${other}")
binary_reject("invalid trusted binary checksum" "${key}" "")
binary_reject("invalid trusted binary checksum" "${key}" "wrong")
binary_reject("parent traversal" "${key}" "${hash}" "-Ddest=${root}/alias/../in-cache")
binary_reject("writable cache" "${key}" "${hash}" "-Dpublish=${prefix}" -DSHUTTLE_CACHE_READ_ONLY=ON)
file(WRITE "${prefix}/hello" "change")
binary_reject("already published" "${key}" "${hash}" "-Dpublish=${prefix}")
if(UNIX)
  set(alias "${cache}/${key}/prefix/alias")
  file(REMOVE "${alias}")
  file(CREATE_LINK "hello" "${alias}" SYMBOLIC)
  binary_reject("binary checksum mismatch" "${key}" "${hash}")
  file(REMOVE "${alias}")
  file(WRITE "${alias}" "link:hello")
endif()
file(WRITE "${cache}/${key}/prefix/hello" "damage")
binary_reject("binary checksum mismatch" "${key}" "${hash}")
file(WRITE "${cache}/${key}/prefix/hello" "world")
set(SHUTTLE_CACHE_READ_ONLY ON)
shuttle_restore_binary(${args} PREFIX "${dest}/" SHA256 "${hash}")
file(READ "${dest}/hello" restored)
if(NOT restored STREQUAL "world" OR NOT hash STREQUAL repeat)
  message(FATAL_ERROR "Incorrect restored tree")
endif()
unset(SHUTTLE_CACHE_READ_ONLY)
set(build "${root}/build")
set(src "${CMAKE_CURRENT_LIST_DIR}")
set(
  configure
  "${CMAKE_COMMAND}"
  -S
  "${src}"
  "-Drepo=${repo}"
  -DCMAKE_BUILD_TYPE=Debug
)
execute_process(COMMAND ${configure} -B "${build}" "-DCMAKE_INSTALL_PREFIX=${root}/producer" COMMAND_ERROR_IS_FATAL ANY)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${build}" --config Debug --target install
  COMMAND_ERROR_IS_FATAL ANY
)
file(READ "${build}/key" producer_key)
shuttle_publish_binary(digest CACHE "${cache}" PREFIX "${root}/producer" KEY "${producer_key}")
file(REMOVE_RECURSE "${root}/producer" "${build}")
execute_process(
  COMMAND ${configure} -B "${build}" "-Dcache=${cache}" "-Ddigest=${digest}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${build}" --config Debug
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${build}" -C Debug --no-tests=error --output-on-failure
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${root}")
