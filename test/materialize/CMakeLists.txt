cmake_minimum_required(VERSION 3.24)
project(Materialize LANGUAGES NONE)
if(fixture_case STREQUAL "Subdir")
  shuttle_register_source(Child . fixture::child SOURCE_SUBDIR child)
elseif(fixture_case STREQUAL "Entry")
  add_library(entry INTERFACE)
  add_library(fixture::child ALIAS entry)
  shuttle_register_source(Child .. fixture::child SOURCE_SUBDIR materialize)
else()
  shuttle_register_source(
    Child
    child
    fixture::child
    OPTIONS
    source=upstream
    binary=private
    adapter=local
    key=variable
    FEATURE_ORIGIN=OFF
    FEATURE=ON
  )
endif()
find_package(Child REQUIRED)
if(fixture_case STREQUAL "Options")
  shuttle_get_selection(Child selected)
  if(NOT "FEATURE_ORIGIN=OFF" IN_LIST selected_OPTIONS)
    message(FATAL_ERROR "Option and its origin share a property")
  endif()
endif()
