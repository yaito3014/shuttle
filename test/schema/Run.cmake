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
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" -S "${src}" -B "${root}/override" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" "-DSHUTTLE_GRAPH_LOCK=${graph}"
    "-DSHUTTLE_SOURCE_DIR_ShuttleNative=${src}/lib" -DSHUTTLE_ALLOW_OVERRIDES=ON
  RESULT_VARIABLE rc
  ERROR_VARIABLE why
)
if(rc EQUAL 0 OR NOT why MATCHES "resolution locks require canonical")
  message(FATAL_ERROR "Expected early graph override rejection ${why}")
endif()
configure_case(low 1.0 ON -DSHUTTLE_CANDIDATE_ORDER=LOWEST)
configure_case(first 1.5 ON -DSHUTTLE_CANDIDATE_ORDER=DECLARED)
configure_case(callback 1.0 ON -DSHUTTLE_ORDER_CALLBACK=reverse_choices)
configure_case(pin 2.0 OFF -DSHUTTLE_PIN_Twin=1 -DSHUTTLE_PIN_Codec=2.0 -DSHUTTLE_ORIGIN_POLICY=SOURCE -DSHUTTLE_PIN_ShuttleNative=2)

configure_case(lower 2.0 OFF -DSHUTTLE_PIN_ShuttleNative=2 -Dcheck_lower=ON)
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" -S "${src}" -B "${root}/missing" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" -Dexpected=2.0 -Dcheck_missing=ON
    -DSHUTTLE_PIN_ShuttleNative=2
  RESULT_VARIABLE rc
  ERROR_VARIABLE why
)
if(rc EQUAL 0 OR NOT why MATCHES "missing mapped target")
  message(FATAL_ERROR "Missing target in initial native lookup ${why}")
endif()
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
