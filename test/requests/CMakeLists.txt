cmake_minimum_required(VERSION 3.24)
project(Requests LANGUAGES NONE)
list(PREPEND CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/prefix")
shuttle_register_source(
  Managed
  ../workspace/source
  fixture::workspace
  VERSION
  1.2.0
  COMPATIBILITY
  SameMajorVersion
  COMPONENTS
  core=fixture::workspace
)

if(fixture_case STREQUAL "Module")
  find_package(Managed MODULE REQUIRED)
  return()
elseif(fixture_case STREQUAL "Unknown")
  shuttle_register_source(Unversioned ../workspace/source fixture::workspace)
  shuttle_try_resolve(found Unversioned 1 QUIET)
  if(found OR TARGET fixture::workspace)
    message(FATAL_ERROR "Unversioned sources cannot satisfy a version constraint")
  endif()
  shuttle_try_resolve(found Unversioned REQUIRED)
  if(NOT found)
    message(FATAL_ERROR "Expected an unconstrained request to succeed")
  endif()
  return()
elseif(fixture_case STREQUAL "Required")
  find_package(Managed 1 REQUIRED COMPONENTS absent)
  return()
endif()

find_package(Managed 1.1 EXACT QUIET)
if(Managed_FOUND OR TARGET fixture::workspace)
  message(FATAL_ERROR "Incompatible exact version should fail before materialization")
endif()
find_package(Managed 1.2.0 EXACT REQUIRED COMPONENTS core OPTIONAL_COMPONENTS absent)
if(NOT Managed_core_FOUND OR Managed_absent_FOUND OR NOT Managed_VERSION STREQUAL "1.2.0")
  message(FATAL_ERROR "Incorrect package result")
endif()
find_package(Managed 1.0...<1.2 QUIET CONFIG)
if(Managed_FOUND)
  message(FATAL_ERROR "Accepted exclusive upper bound")
endif()
find_package(Managed 1.0...1.2 CONFIG REQUIRED)
find_package(Managed 0.9 QUIET)
if(Managed_FOUND)
  message(FATAL_ERROR "Expected major version mismatch")
endif()
find_package(Managed QUIET COMPONENTS absent)
if(Managed_FOUND OR NOT Managed_NOT_FOUND_MESSAGE MATCHES "missing required component")
  message(FATAL_ERROR "Expected a missing component diagnostic")
endif()
find_package(Managed REQUIRED COMPONENTS core)
if(NOT Managed_FOUND OR Managed_NOT_FOUND_MESSAGE)
  message(FATAL_ERROR "Failed request contaminated subsequent request")
endif()
