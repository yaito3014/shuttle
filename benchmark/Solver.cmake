cmake_minimum_required(VERSION 3.24)
if(NOT DEFINED count)
  set(count 32)
endif()
if(NOT count MATCHES "^[1-9][0-9]*$")
  message(FATAL_ERROR "Specify a positive package count")
endif()
include("${CMAKE_CURRENT_LIST_DIR}/../cmake/Shuttle.cmake")
shuttle_register_source(Base "${CMAKE_CURRENT_LIST_DIR}" Base::Base VERSION 1.5)
set(
  collection
  [[{"versions":{
"1":{"path":".","requires":{"Base":{"version":"1...<2"}}},
"2":{"path":"unavailable","requires":{"Base":{"version":"2"}}}
}}]]
)
foreach(i RANGE 1 ${count})
  shuttle_register_candidates("Member${i}" "${collection}" BASE_DIR "${CMAKE_CURRENT_LIST_DIR}")
endforeach()
string(TIMESTAMP start "%s%f" UTC)
shuttle_select_candidates()
string(TIMESTAMP end "%s%f" UTC)
math(EXPR total "(${end}-${start})/1000")
get_property(attempts GLOBAL PROPERTY _SHUTTLE_SEARCH_COUNT)
math(EXPR expected "${count}*2")
message(STATUS "solver packages=${count} attempts=${attempts} elapsed_ms=${total}")
if(NOT attempts EQUAL expected OR (max_ms AND total GREATER max_ms))
  message(FATAL_ERROR "Solver budget exceeded")
endif()
