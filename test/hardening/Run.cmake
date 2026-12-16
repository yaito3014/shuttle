cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/hardening-${nonce}")
file(WRITE "${root}/CMakeLists.txt" "")
function(reject_manifest data expected)
  file(WRITE "${root}/workspace.json" "${data}")
  execute_process(
    COMMAND "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" -DSHUTTLE_ACTION=PLAN -P "${repo}/cmake/ShuttleTool.cmake"
    RESULT_VARIABLE result
    ERROR_VARIABLE error
  )
  if(result EQUAL 0 OR NOT error MATCHES "${expected}")
    message(FATAL_ERROR "Expected ${expected} in ${error}")
  endif()
endfunction()
reject_manifest([[{"schema_version":1,"packages":{"A;B":{"path":"."}}}]] "invalid JSON member")
reject_manifest([[{"schema_version":1,"packages":{"A":{"path":".","compatibility":"future"}}}]] "invalid compatibility")
reject_manifest([[{"schema_version":1,"packages":{"A":{"path":".","aliases":["A1","SOURCE","missing"]}}}]] "reserved registration")
file(REMOVE_RECURSE "${root}")
