cmake_minimum_required(VERSION 3.24)
project(Options LANGUAGES NONE)
set(SHUTTLE_TRACE_FILE "${CMAKE_BINARY_DIR}/decisions.jsonl")
file(WRITE "${SHUTTLE_TRACE_FILE}" "")
function(custom_adapter name source binary)
  if(NOT DEFINED ENABLE_FEATURE OR NOT name STREQUAL "Common")
    message(FATAL_ERROR "Missing adapter options")
  endif()
  set(UPSTREAM_EXTRAS "${ENABLE_FEATURE}")
  add_subdirectory("${source}" "${binary}")
  add_library(fixture::common ALIAS internal_impl)
endfunction()
shuttle_register_source(
  Common
  upstream
  fixture::common
  ADAPTER
  custom_adapter
  ALIASES
  Shared
  COMPONENTS
  tools=extras
)
shuttle_register_source(Left left fixture::left)
shuttle_register_source(Right right fixture::right)
if(fixture_case MATCHES "Reverse")
  find_package(Right REQUIRED)
  find_package(Left REQUIRED)
else()
  find_package(Left REQUIRED)
  find_package(Right REQUIRED)
endif()
if(DEFINED ENABLE_FEATURE)
  message(FATAL_ERROR "Source options leaked")
endif()

shuttle_explain(Shared explanation)
file(STRINGS "${SHUTTLE_TRACE_FILE}" events)
set(count 0)
foreach(event IN LISTS events)
  string(JSON canonical GET "${event}" canonical)
  string(JSON decision GET "${event}" decision)
  if(canonical STREQUAL "Common" AND decision STREQUAL "MATERIALIZE")
    math(EXPR count "${count}+1")
  endif()
endforeach()
if(NOT count EQUAL 1 OR NOT explanation MATCHES "Common.*RESOLVED")
  message(FATAL_ERROR "Unexpected decision history ${explanation}")
endif()

find_package(Shared REQUIRED COMPONENTS tools OPTIONAL_COMPONENTS missing)
if(NOT Shared_tools_FOUND OR Shared_missing_FOUND OR DEFINED UPSTREAM_EXTRAS)
  message(FATAL_ERROR "Incorrect adapter result")
endif()
