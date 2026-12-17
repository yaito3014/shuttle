cmake_minimum_required(VERSION 3.24)
file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}/../.." repo)
set(provider "${repo}/cmake/ShuttleProvider.cmake")
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/schemas-${nonce}")
set(src "${CMAKE_CURRENT_LIST_DIR}")
function(configure_case label expected native)
  execute_process(
    COMMAND
      "${CMAKE_COMMAND}" -S "${src}" -B "${root}/${label}" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" "-Dexpected=${expected}" "-Dexpect_native=${native}"
      -DSHUTTLE_OFFLINE=ON ${ARGN}
    COMMAND_ERROR_IS_FATAL ANY
  )
endfunction()
set(graph "${root}/graph.json")
configure_case(high 2.0 OFF "-DSHUTTLE_GRAPH_LOCK=${graph}" -DSHUTTLE_GRAPH_ACTION=UPDATE)
file(READ "${graph}" json)
string(JSON json SET "${json}" "$schema" [["graph-v1.schema.json"]])
file(WRITE "${graph}" "${json}")
configure_case(high 2.0 OFF "-DSHUTTLE_GRAPH_LOCK=${graph}" -DSHUTTLE_GRAPH_ACTION=VERIFY)
configure_case(low 1.0 ON -DSHUTTLE_CANDIDATE_ORDER=LOWEST)
configure_case(first 1.5 ON -DSHUTTLE_CANDIDATE_ORDER=DECLARED)
configure_case(pin 2.0 OFF -DSHUTTLE_PIN_Codec=2.0 -DSHUTTLE_ORIGIN_POLICY=SOURCE -DSHUTTLE_PIN_ShuttleNative=2)

set(consumer "${repo}/example/use_provider/app")
set(workspace "${repo}/example/workspace_v2")
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" -S "${consumer}" -B "${root}/app" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" "-DSHUTTLE_WORKSPACE=${workspace}"
    -DSHUTTLE_RESOLUTION=STRICT
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${root}/app" --config Debug
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${root}/app" -C Debug --output-on-failure --no-tests=error
  COMMAND_ERROR_IS_FATAL ANY
)
include("${src}/Documents.cmake")
file(REMOVE_RECURSE "${root}")
