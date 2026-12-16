cmake_minimum_required(VERSION 3.24)
set(root "${CMAKE_CURRENT_BINARY_DIR}/graph space")
file(COPY "${repo}/example/use_provider/" DESTINATION "${root}")
set(tool "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}")
set(script "${repo}/cmake/ShuttleTool.cmake")
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=PLAN -P "${script}" ERROR_VARIABLE plan COMMAND_ERROR_IS_FATAL ANY)
string(
  JSON version
  GET "${plan}"
  packages
  viewer
  requires
  codec
  version
)
if(NOT version STREQUAL "1" OR EXISTS "${root}/CMakeCache.txt")
  message(FATAL_ERROR "Invalid plan")
endif()
