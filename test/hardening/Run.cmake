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
function(reject_archive reason member)
  set(archive "${root}/invalid.tar")
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E tar cf "${archive}" "${member}"
    WORKING_DIRECTORY "${root}/stage"
    COMMAND_ERROR_IS_FATAL ANY
  )
  file(SHA256 "${archive}" digest)
  execute_process(
    COMMAND
      "${CMAKE_COMMAND}" "-DSHUTTLE_DESTINATION=${root}/restored" "-DSHUTTLE_BUNDLE=${archive}" "-DSHUTTLE_BUNDLE_SHA256=${digest}" -P
      "${repo}/cmake/ShuttleImport.cmake"
    RESULT_VARIABLE result
    ERROR_VARIABLE error
  )
  if(result EQUAL 0 OR EXISTS "${root}/restored" OR NOT error MATCHES "${reason}")
    message(FATAL_ERROR "Expected ${reason} in ${error}")
  endif()
endfunction()
file(WRITE "${root}/stage/input" "plain")
reject_archive("incomplete bundle" input)
if(UNIX)
  reject_archive("unsafe archive" "../CMakeLists.txt")
  file(CREATE_LINK "../CMakeLists.txt" "${root}/stage/link" SYMBOLIC)
  reject_archive("escaping link" link)
endif()
file(REMOVE_RECURSE "${root}")
