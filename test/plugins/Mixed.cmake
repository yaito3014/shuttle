cmake_minimum_required(VERSION 3.24)
include("${repo}/cmake/Shuttle.cmake")

# Direct registration works without an automatic workspace or plugin loader.
function(test_query out packages settings context)
  set(
    ${out}
    [[{
    "schema_version":2,
    "dependencies":{
      "Left":{"candidates":[{"kind":"backend","backend":"left","request":{}}]},
      "Right":{"candidates":[{"kind":"backend","backend":"right","request":{}}]}
    }
  }]]
    PARENT_SCOPE
  )
endfunction()

function(test_resolve out requests context)
  string(JSON backend GET "${context}" name)
  string(JSON n LENGTH "${requests}")
  string(JSON package MEMBER "${requests}" 0)
  string(TOLOWER "${package}" expected)
  if(NOT n EQUAL 1 OR NOT backend STREQUAL expected)
    message(FATAL_ERROR "Requests from multiple backends were combined")
  endif()
  set(graph [[{"packages":{}}]])
  string(JSON graph SET "${graph}" packages "${package}" [["1.0"]])
  if(CASE STREQUAL "overlap" OR backend STREQUAL "left")
    string(JSON graph SET "${graph}" packages Common [["dep/1"]])
  endif()
  set(${out} "${graph}" PARENT_SCOPE)
endfunction()

function(test_unused)
  message(FATAL_ERROR "Unexpected callback during planning")
endfunction()

shuttle_register_registry_plugin(
  NAME
  stub
  API_VERSION
  1
  QUERY
  test_query
)
foreach(name IN ITEMS left right)
  shuttle_register_backend(
    NAME
    "${name}"
    API_VERSION
    1
    RESOLVE
    test_resolve
    VERIFY
    test_unused
    MATERIALIZE
    test_unused
  )
endforeach()
shuttle_import_registry(PLUGIN stub PACKAGES Left Right)
shuttle_select_candidates()
if(CASE STREQUAL "late")
  shuttle_register_source(Common "${CMAKE_CURRENT_LIST_DIR}" test::common)
endif()
shuttle_plan(plan)
string(JSON count LENGTH "${plan}" packages)
if(NOT count EQUAL 2)
  message(FATAL_ERROR "Unexpected plan ${plan}")
endif()
