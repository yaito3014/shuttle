cmake_minimum_required(VERSION 3.24)
include("${repo}/cmake/Shuttle.cmake")
shuttle_register_candidates(Codec [[{"aliases":["Alias"],"versions":{"1.9":{"path":"old"},"1.10":{"path":"new"}}}]])
shuttle_list_candidates(available Alias)
list(LENGTH available count)
get_property(key GLOBAL PROPERTY _SHUTTLE_CANDIDATE_Codec)
_shuttle_order(desc "${key}")
set(SHUTTLE_CANDIDATE_ORDER LOWEST)
_shuttle_order(asc "${key}")
set(SHUTTLE_PIN_Codec 1.10)
_shuttle_order(pin "${key}")
if(NOT count EQUAL 2 OR NOT asc STREQUAL "1.9;1.10" OR NOT desc STREQUAL "1.10;1.9" OR NOT pin STREQUAL "1.10")
  message(FATAL_ERROR "Incorrect numeric ordering or pin")
endif()

set(src "${CMAKE_CURRENT_LIST_DIR}")
set(configure "${CMAKE_COMMAND}" -S "${src}" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}")
execute_process(COMMAND ${configure} -B "${CMAKE_CURRENT_BINARY_DIR}/pick" --fresh COMMAND_ERROR_IS_FATAL ANY)

execute_process(
  COMMAND ${configure} -B "${CMAKE_CURRENT_BINARY_DIR}/custom" --fresh -DSHUTTLE_CANDIDATE_ORDER=LOWEST -DSHUTTLE_ORDER_CALLBACK=order_candidates
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND ${configure} -B "${CMAKE_CURRENT_BINARY_DIR}/invalid" --fresh -Dinvalid=ON -DSHUTTLE_ORDER_CALLBACK=order_candidates
  RESULT_VARIABLE result
  ERROR_VARIABLE error
)
if(result EQUAL 0 OR NOT error MATCHES "must permute releases")
  message(FATAL_ERROR "Expected invalid permutation diagnostic, got ${error}")
endif()

set(replay "${CMAKE_CURRENT_BINARY_DIR}/candidate-lock")
execute_process(
  COMMAND ${configure} -B "${replay}" --fresh "-DSHUTTLE_GRAPH_LOCK=${replay}/lock.json" -DSHUTTLE_GRAPH_ACTION=UPDATE
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(COMMAND ${configure} -B "${replay}" COMMAND_ERROR_IS_FATAL ANY)
