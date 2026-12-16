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
