cmake_minimum_required(VERSION 3.24)
project(GitRefs LANGUAGES NONE)
get_property(inputs DIRECTORY PROPERTY CMAKE_CONFIGURE_DEPENDS)
if(SHUTTLE_GRAPH_LOCK AND NOT SHUTTLE_GRAPH_LOCK IN_LIST inputs)
  message(FATAL_ERROR "Graph lock missing from configure dependencies")
endif()
find_package(Branch CONFIG REQUIRED)
get_target_property(actual Branch::Branch REVISION_MARKER)
if(NOT actual STREQUAL expected)
  message(FATAL_ERROR "Expected ${expected} checkout, got ${actual}")
endif()
if(imperative)
  shuttle_register_dependency(
    Direct
    TARGET
    test::direct
    GIT_REPOSITORY
    "${upstream}"
    GIT_TAG
    release/stable
  )
endif()
shuttle_source_lock(lock)
file(WRITE "${CMAKE_BINARY_DIR}/selected.json" "${lock}")
