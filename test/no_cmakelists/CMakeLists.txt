cmake_minimum_required(VERSION 3.24)
project(NoCMakeLists LANGUAGES NONE)

function(tiny_adapter name source binary)
  add_library(tiny INTERFACE)
  add_library(tiny::tiny ALIAS tiny)
  target_include_directories(tiny INTERFACE "${source}/include")
endfunction()

set(adapter "")
if(fixture_case MATCHES "Adapter$")
  set(adapter ADAPTER tiny_adapter)
endif()

set(upstream "${CMAKE_CURRENT_SOURCE_DIR}/upstream")
if(fixture_case MATCHES "^Local")
  shuttle_register_source(tiny "${upstream}" tiny::tiny ${adapter})
elseif(fixture_case STREQUAL "Candidate")
  file(
    WRITE "${CMAKE_BINARY_DIR}/workspace.json"
    "{\"schema_version\":2,\"dependencies\":{\"tiny\":{\"candidates\":[{\"kind\":\"local\",\"path\":\"${upstream}\"}]}}}"
  )
  shuttle_load_workspace("${CMAKE_BINARY_DIR}")
else()
  set(archive "${CMAKE_BINARY_DIR}/tiny.tar.gz")
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E tar czf "${archive}" upstream
    WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
    COMMAND_ERROR_IS_FATAL ANY
  )
  file(SHA256 "${archive}" digest)
  set(url "file://${archive}")
  if(WIN32)
    set(url "file:///${archive}")
  endif()
  shuttle_register_dependency(
    tiny
    TARGET
    tiny::tiny
    URL
    "${url}"
    SHA256
    "${digest}"
    SOURCE_SUBDIR
    upstream
    ${adapter}
  )
endif()

find_package(tiny REQUIRED)
get_target_property(include tiny::tiny INTERFACE_INCLUDE_DIRECTORIES)
if(NOT EXISTS "${include}/tiny/tiny.hpp")
  message(FATAL_ERROR "Adapter did not expose the header: ${include}")
endif()
