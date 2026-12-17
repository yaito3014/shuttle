# Use -C to initialize a build tree, or -P shuttle.cmake -- <command> for the CLI.
cmake_minimum_required(VERSION 3.24)
if(CMAKE_SCRIPT_MODE_FILE)
  include("${CMAKE_CURRENT_LIST_DIR}/cmake/ShuttleCli.cmake")
  return()
endif()

# CMake reads initial cache files before project(). Defer discovery to the
# provider so it uses the actual source directory, including with -S or a preset.
set(_shuttle_provider "${CMAKE_CURRENT_LIST_DIR}/cmake/ShuttleProvider.cmake")
message(DEBUG "Shuttle: configuring provider hook ${_shuttle_provider}")
# Re-running the helper from a different installation should replace only
# the hook previously added by this helper.
if(DEFINED _SHUTTLE_PRELOAD_PROVIDER AND NOT _SHUTTLE_PRELOAD_PROVIDER STREQUAL _shuttle_provider)
  list(REMOVE_ITEM CMAKE_PROJECT_TOP_LEVEL_INCLUDES "${_SHUTTLE_PRELOAD_PROVIDER}")
endif()
if(NOT _shuttle_provider IN_LIST CMAKE_PROJECT_TOP_LEVEL_INCLUDES)
  list(APPEND CMAKE_PROJECT_TOP_LEVEL_INCLUDES "${_shuttle_provider}")
  set(_SHUTTLE_PRELOAD_PROVIDER "${_shuttle_provider}" CACHE INTERNAL "Provider added by shuttle.cmake")
endif()
set(CMAKE_PROJECT_TOP_LEVEL_INCLUDES "${CMAKE_PROJECT_TOP_LEVEL_INCLUDES}" CACHE STRING "Scripts loaded by the first project() call" FORCE)
unset(_shuttle_provider)
set(SHUTTLE_AUTO_WORKSPACE ON CACHE BOOL "Discover the Shuttle workspace from the source directory")
