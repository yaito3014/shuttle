cmake_minimum_required(VERSION 3.24)
set(src "${CMAKE_CURRENT_LIST_DIR}")
set(root "${CMAKE_CURRENT_BINARY_DIR}/solve")
set(
  configure
  "${CMAKE_COMMAND}"
  -S
  "${src}"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  -DSHUTTLE_RESOLUTION=STRICT
)
execute_process(COMMAND ${configure} -B "${root}/ok" --fresh COMMAND_ERROR_IS_FATAL ANY)
function(solver_reject reason)
  execute_process(
    COMMAND ${configure} -B "${root}/bad" --fresh ${ARGN}
    RESULT_VARIABLE result
    ERROR_VARIABLE error
  )
  if(result EQUAL 0 OR NOT error MATCHES "${reason}")
    message(FATAL_ERROR "Expected ${reason}, got ${error}")
  endif()
endfunction()
solver_reject("Core 1.5: Codec 2.0|Codec 2.0: Core 2.0" -DSHUTTLE_PIN_Codec=2.0)
solver_reject("no compatible assignment" -Dcached=ON -DSHUTTLE_PIN_Codec=2.0)
execute_process(
  COMMAND ${configure} -B "${root}/cached" --fresh -Dcached=OFF
  COMMAND_ERROR_IS_FATAL ANY
)
solver_reject("no compatible assignment" -DSHUTTLE_STRATEGY=GREEDY)

solver_reject("search limit 1" -DSHUTTLE_MAX_ATTEMPTS=1)
solver_reject("no release Core" -DSHUTTLE_PIN_Core=99)
set(
  plan
  "${CMAKE_COMMAND}"
  "-DSHUTTLE_WORKSPACE=${src}"
  "-DSHUTTLE_SCRATCH_DIR=${root}/scratch"
  -DSHUTTLE_ACTION=PLAN
  -P
  "${repo}/cmake/ShuttleTool.cmake"
)
execute_process(COMMAND ${plan} ERROR_VARIABLE graph COMMAND_ERROR_IS_FATAL ANY)
string(JSON choice GET "${graph}" packages Codec version)
if(NOT choice STREQUAL "1.0")
  message(FATAL_ERROR "Plan disagreed with selection")
endif()

include("${repo}/cmake/Shuttle.cmake")
shuttle_register_candidates(
  First
  [[{"versions":{
  "1":{"path":"core","requires":{"Second":{"options":["FAST=OFF"]}}},
  "2":{"path":"unselected","requires":{"Second":{"options":["FAST=ON"]}}},
  "3":{"path":"unselected","requires":{"First":{}}}
}}]]
  BASE_DIR "${src}"
)
shuttle_register_candidates(Second [[{"versions":{"1":{"path":"codec","options":["FAST=OFF"]}}}]] BASE_DIR "${src}")
shuttle_select_candidates()
shuttle_plan(chosen)
string(JSON version GET "${chosen}" packages First version)
if(NOT version STREQUAL "1")
  message(FATAL_ERROR "Expected backtracking through a cycle and option conflict")
endif()

shuttle_register_source(Native "${src}/app" Native::Native PREFER_INSTALLED)
shuttle_register_candidates(
  Caller
  [[{"versions":{
  "1":{"path":"app"},
  "2":{"path":"unselected","requires":{"Native":{"options":["FAST=ON"]}}}
}}]]
  BASE_DIR "${src}"
)
shuttle_select_candidates()
shuttle_source_lock(lock)
string(JSON version GET "${lock}" sources Caller release)
if(NOT version STREQUAL "1")
  message(FATAL_ERROR "Invalid installed choice in lock")
endif()
shuttle_plan(result)
execute_process(
  COMMAND ${configure} -B "${root}/inc" --fresh -DSHUTTLE_RESOLUTION=INCREMENTAL
  COMMAND_ERROR_IS_FATAL ANY
)
