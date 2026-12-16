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
set(
  configure
  "${CMAKE_COMMAND}"
  -S
  "${src}"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  "-Darchive=${root}/source.tar"
  "-Dpin=${pin}"
  "-DSHUTTLE_CACHE_DIR=${root}/cache"
)
find_program(clang clang)
find_program(readelf readelf)
if(CMAKE_HOST_SYSTEM_NAME STREQUAL "Linux" AND clang AND readelf)
  set(cross TRUE)
  list(APPEND configure "-DCMAKE_TOOLCHAIN_FILE=${src}/arm.cmake")
endif()
execute_process(COMMAND ${configure} -B "${root}/build" COMMAND_ERROR_IS_FATAL ANY)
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
file(REMOVE_RECURSE "${root}")
