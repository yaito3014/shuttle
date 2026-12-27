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

set(work "${CMAKE_CURRENT_BINARY_DIR}/candidate-project")
file(COPY "${src}/switch/" DESTINATION "${work}")
foreach(dir IN ITEMS a b)
  file(COPY "${src}/../common/source/" DESTINATION "${work}/${dir}")
endforeach()
set(
  cmd
  "${CMAKE_COMMAND}"
  -S
  "${work}"
  -B
  "${work}/out"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  "-DCMAKE_PREFIX_PATH=${src}/../common/native_prefix"
)
execute_process(COMMAND ${cmd} --fresh -DSHUTTLE_PIN_ShuttleNative=1 COMMAND_ERROR_IS_FATAL ANY)
file(READ "${work}/out/context" first)
execute_process(COMMAND ${cmd} -DSHUTTLE_PIN_ShuttleNative=2 "-DSHUTTLE_GRAPH_LOCK=${work}/lock" -DSHUTTLE_GRAPH_ACTION=UPDATE COMMAND_ERROR_IS_FATAL ANY)
file(READ "${work}/out/context" second)
if(first STREQUAL second)
  message(FATAL_ERROR "Reused context after changing release")
endif()
file(WRITE "${work}/a/CMakeLists.txt" "message(FATAL_ERROR unexpected-execution)")
execute_process(COMMAND ${cmd} -Ddrift=ON RESULT_VARIABLE result ERROR_VARIABLE error)
if(result EQUAL 0 OR NOT error MATCHES "lock divergence" OR error MATCHES "unexpected-execution")
  message(FATAL_ERROR "Missing path preflight: ${error}")
endif()
file(REMOVE_RECURSE "${work}")

shuttle_register_candidates(Client [[{"versions":{"1":{"path":"client","requires":{"Alias":{"version":"1.10","exact":true}}}}}]])
get_property(client GLOBAL PROPERTY _SHUTTLE_CANDIDATE_Client)
set(choice_${key} 1.9)
set(choice_${client} 1)
_shuttle_check_assignment(error "${key};${client}")
if(NOT error MATCHES "requires Alias")
  message(FATAL_ERROR "Failed to reject an incompatible partial assignment")
endif()
