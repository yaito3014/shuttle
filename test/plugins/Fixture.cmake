function(fixture_query out packages settings context)
  if(NOT packages STREQUAL "Alpha")
    message(FATAL_ERROR "Expected an explicit package selection")
  endif()
  string(JSON channel GET "${settings}" channel)
  if(NOT channel STREQUAL "stable")
    message(FATAL_ERROR "Missing registry settings")
  endif()
  if(CASE STREQUAL "bad_catalog")
    set(${out} "{}" PARENT_SCOPE)
    return()
  endif()
  set(
    ${out}
    [[{
    "schema_version":2,
    "dependencies":{
      "Alpha":{"components":{"extra":"test::extra"},"candidates":[
        {"kind":"backend","version":"1.0","backend":"dummy","request":{"package":"a"}}
      ]},
      "Excluded":{"candidates":[{"kind":"backend","backend":"unregistered","request":{}}]}
    }
  }]]
    PARENT_SCOPE
  )
endfunction()

function(dummy_resolve out requests context)
  get_property(called GLOBAL PROPERTY RESOLVED SET)
  if(called)
    message(FATAL_ERROR "Backend resolved more than once")
  endif()
  set_property(GLOBAL PROPERTY RESOLVED TRUE)
  string(JSON n LENGTH "${requests}")
  string(JSON ref GET "${requests}" beta-id request reference)
  string(JSON profile GET "${context}" settings profile)
  string(JSON ver GET "${context}" api_version)
  string(JSON offline GET "${context}" offline)
  string(JSON read_only GET "${context}" read_only)
  if(NOT n EQUAL 2 OR NOT ref STREQUAL "b;2" OR NOT profile STREQUAL "debug;test" OR NOT ver STREQUAL "1")
    message(FATAL_ERROR "Incorrect batch ${requests} ${context}")
  endif()
  if(SHUTTLE_ACTION MATCHES "^(VERIFY_CACHE|CACHE_STATUS)$" AND NOT (offline AND read_only))
    message(FATAL_ERROR "Missing cache policy")
  endif()
  set(graph [[{"packages":{"Alpha":"a/1","beta-id":"b/2","Transitive":"lib/1"}}]])
  if(CASE STREQUAL "changed")
    string(JSON graph SET "${graph}" packages Transitive [["lib/2"]])
  elseif(CASE STREQUAL "incomplete")
    string(JSON graph REMOVE "${graph}" packages Alpha)
  endif()
  set(${out} "${graph}" PARENT_SCOPE)
endfunction()

function(dummy_verify out requests graph context)
  get_property(verified GLOBAL PROPERTY VERIFIED SET)
  if(verified)
    message(FATAL_ERROR "Duplicate backend verification")
  endif()
  set_property(GLOBAL PROPERTY VERIFIED TRUE)
  if(CASE STREQUAL "unverified")
    return()
  endif()
  string(JSON dep GET "${graph}" packages Transitive)
  if(NOT dep STREQUAL "lib/1")
    message(FATAL_ERROR "Missing external graph")
  endif()
  set(${out} TRUE PARENT_SCOPE)
endfunction()

function(dummy_prefetch out requests graph context)
  if(SHUTTLE_CACHE_READ_ONLY)
    message(FATAL_ERROR "Unexpected prefetch in read-only mode")
  endif()
  file(WRITE "${MARKER}" "prefetched")
  set(${out} TRUE PARENT_SCOPE)
endfunction()

function(dummy_materialize out requests graph context)
  if(CASE STREQUAL "policy")
    string(JSON offline GET "${context}" offline)
    string(JSON read_only GET "${context}" read_only)
    if(NOT offline OR NOT read_only)
      message(FATAL_ERROR "Lost global cache policy")
    endif()
  endif()
  if(CMAKE_SCRIPT_MODE_FILE OR TARGET test::beta)
    message(FATAL_ERROR "Unexpected materialization")
  endif()
  if(MARKER)
    file(WRITE "${MARKER}" "materialized")
  endif()
  string(JSON alpha GET "${requests}" Alpha target)
  string(JSON beta GET "${requests}" beta-id target)
  add_library("${alpha}" INTERFACE IMPORTED GLOBAL)
  add_library(test::extra INTERFACE IMPORTED GLOBAL)
  if(NOT CASE STREQUAL "missing_target")
    add_library("${beta}" INTERFACE IMPORTED GLOBAL)
  endif()
  set(${out} TRUE PARENT_SCOPE)
endfunction()

shuttle_register_registry_plugin(
  NAME
  fixture
  API_VERSION
  1
  QUERY
  fixture_query
  SUPPORTS_OFFLINE
  SUPPORTS_READ_ONLY
)
set(flags SUPPORTS_READ_ONLY SUPPORTS_OFFLINE PREFETCH dummy_prefetch)
if(CASE STREQUAL "limited")
  set(flags "")
endif()
shuttle_register_backend(
  NAME
  dummy
  API_VERSION
  1
  RESOLVE
  dummy_resolve
  VERIFY
  dummy_verify
  MATERIALIZE
  dummy_materialize
  ${flags}
)
