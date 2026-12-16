cmake_minimum_required(VERSION 3.24)
project(Contexts LANGUAGES C)
shuttle_register_dependency(
  Tools
  TARGET
  demo::tools
  URL
  "file://${archive}"
  SHA256
  "${pin}"
  SOURCE_SUBDIR
  input
)
shuttle_prepare_context(host Tools HOST OPTIONS BUILD_TOOL=ON)
shuttle_prepare_context(target Tools TARGET OPTIONS BUILD_TOOL=OFF)
if(host_SOURCE STREQUAL target_SOURCE OR host_ROOT STREQUAL target_ROOT OR host_OPTIONS STREQUAL target_OPTIONS)
  message(FATAL_ERROR "Contexts were not isolated")
endif()

set(exe generate)
if(CMAKE_HOST_WIN32)
  string(APPEND exe ".exe")
endif()
shuttle_add_external(demo::generate PACKAGE Tools ROLE HOST KIND EXECUTABLE ARTIFACT "bin/${exe}" OPTIONS BUILD_TOOL=ON)
set(generated "${CMAKE_CURRENT_BINARY_DIR}/generated.h")
add_custom_command(OUTPUT "${generated}" COMMAND "$<TARGET_FILE:demo::generate>" "${generated}" DEPENDS demo::generate VERBATIM)
add_library(consumer STATIC consumer.c "${generated}")
target_include_directories(consumer PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")

shuttle_add_external(
  demo::runtime
  PACKAGE Tools
  ROLE TARGET
  KIND STATIC
  ARTIFACT "lib/${CMAKE_STATIC_LIBRARY_PREFIX}runtime${CMAKE_STATIC_LIBRARY_SUFFIX}"
  OPTIONS BUILD_TOOL=OFF
  INCLUDE_DIR include
  BYPRODUCTS include/runtime.h
)
target_link_libraries(consumer PRIVATE demo::runtime)
