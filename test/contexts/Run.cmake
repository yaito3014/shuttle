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
execute_process(COMMAND ${configure} -B "${root}/build" COMMAND_ERROR_IS_FATAL ANY)
file(GLOB entries "${root}/cache/sources/*")
list(LENGTH entries n)
if(NOT n EQUAL 1)
  message(FATAL_ERROR "Context sources were fetched twice")
endif()
file(REMOVE_RECURSE "${root}")
