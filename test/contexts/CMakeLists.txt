cmake_minimum_required(VERSION 3.24)
project(Contexts LANGUAGES NONE)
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
