cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/contexts-${nonce}")
set(src "${CMAKE_CURRENT_LIST_DIR}")
file(MAKE_DIRECTORY "${root}")
execute_process(
  COMMAND "${CMAKE_COMMAND}" -E tar cf "${root}/source.tar" input
  WORKING_DIRECTORY "${src}"
  COMMAND_ERROR_IS_FATAL ANY
)
file(SHA256 "${root}/source.tar" pin)
set(uri_root "${root}")
if(WIN32)
  set(uri_root "/${root}")
endif()
set(
  configure
  "${CMAKE_COMMAND}"
  -S
  "${src}"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  "-Darchive=${uri_root}/source.tar"
  "-Dpin=${pin}"
  "-DSHUTTLE_CACHE_DIR=${root}/cache"
)
find_program(clang clang)
find_program(readelf readelf)
if(CMAKE_HOST_SYSTEM_NAME STREQUAL "Linux" AND clang AND readelf)
  set(cross TRUE)
  list(APPEND configure "-DCMAKE_TOOLCHAIN_FILE=${src}/arm.cmake")
endif()
file(WRITE "${root}/host.cmake" "set(HOST_ABI 1)\n")
list(APPEND configure "-DSHUTTLE_GRAPH_LOCK=${root}/contexts.json" "-DSHUTTLE_HOST_TOOLCHAIN=${root}/host.cmake")
execute_process(COMMAND ${configure} -DSHUTTLE_GRAPH_ACTION=CREATE -B "${root}/build" COMMAND_ERROR_IS_FATAL ANY)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${root}/build" --parallel 3
  COMMAND_ERROR_IS_FATAL ANY
)
file(GLOB headers "${root}/build/_shuttle/external/*/prefix/include/runtime.h")
list(LENGTH headers count)
if(NOT count EQUAL 1)
  message(FATAL_ERROR "Expected a single installed runtime header")
endif()
file(TIMESTAMP "${root}/build/generated.h" before "%s.%f")
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${root}/build" --parallel 3
  COMMAND_ERROR_IS_FATAL ANY
)
file(TIMESTAMP "${root}/build/generated.h" after "%s.%f")
if(NOT before STREQUAL after)
  message(FATAL_ERROR "Unnecessary generator execution")
endif()
if(cross)
  file(GLOB_RECURSE objects "${root}/build/*/consumer.c.obj" "${root}/build/*/consumer.c.o")
  execute_process(COMMAND "${readelf}" -h ${objects} OUTPUT_VARIABLE elf COMMAND_ERROR_IS_FATAL ANY)
  if(NOT elf MATCHES "AArch64")
    message(FATAL_ERROR "Expected a cross-compiled object")
  endif()
endif()
file(GLOB entries "${root}/cache/sources/*")
list(LENGTH entries n)
if(NOT n EQUAL 1)
  message(FATAL_ERROR "Context sources were fetched twice")
endif()
file(REMOVE "${root}/source.tar")
list(APPEND configure -DSHUTTLE_OFFLINE=ON -DSHUTTLE_CACHE_READ_ONLY=ON)
execute_process(COMMAND ${configure} -B "${root}/replay" COMMAND_ERROR_IS_FATAL ANY)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${root}/replay" --parallel 3
  COMMAND_ERROR_IS_FATAL ANY
)
file(WRITE "${root}/host.cmake" "set(HOST_ABI 2)\n")
execute_process(COMMAND ${configure} -B "${root}/drift" RESULT_VARIABLE result ERROR_VARIABLE reason)
if(result EQUAL 0 OR NOT reason MATCHES "Tools.HOST")
  message(FATAL_ERROR "Expected host divergence: ${reason}")
endif()
string(REPEAT "a" 64 different)
execute_process(COMMAND ${configure} -B "${root}/changed" "-Dpin=${different}" RESULT_VARIABLE result ERROR_VARIABLE reason)
if(result EQUAL 0 OR NOT reason MATCHES "lock divergence at inputs.sources.Tools")
  message(FATAL_ERROR "Source drift was not rejected before acquisition: ${reason}")
endif()
file(REMOVE_RECURSE "${root}")
