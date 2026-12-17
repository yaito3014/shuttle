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
  # CMake wraps diagnostics at different words depending on the workspace path.
  string(REGEX REPLACE "[ \t\r\n]+" " " diagnostic "${error}")
  if(result EQUAL 0 OR NOT diagnostic MATCHES "${expected}")
    message(FATAL_ERROR "Expected ${expected} in ${error}")
  endif()
endfunction()
reject_manifest([[{"schema_version":1,"$schema":false}]] "must be a JSON STRING")
reject_manifest([[{"schema_version":1,"packages":{"A":{"path":".","requires":{"A":"{}"}}}}]] "JSON OBJECT")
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
include("${repo}/cmake/Shuttle.cmake")
set(cache "${root}/cache[1]")
file(WRITE "${cache}/src/file" "first")
_shuttle_tree_hash(first "${cache}/src" SOURCE)
file(WRITE "${cache}/src/file" "second")
_shuttle_tree_hash(second "${cache}/src" SOURCE)
if(first STREQUAL second)
  message(FATAL_ERROR "Bracketed root lost checksum coverage")
endif()
if(UNIX)
  set(tool "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" "-DSHUTTLE_BUNDLE=${root}/out.tar" -DSHUTTLE_BUNDLE_INPUTS=files)
  file(WRITE "${root}/workspace.json" [[{"schema_version":1}]])
  execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=CREATE -P "${repo}/cmake/ShuttleTool.cmake" COMMAND_ERROR_IS_FATAL ANY)
  foreach(name IN ITEMS "test:1" "a[")
    file(WRITE "${root}/files/${name}" "one")
    if(name STREQUAL "a[")
      file(CREATE_LINK "../../CMakeLists.txt" "${root}/files/z" SYMBOLIC)
    endif()
    execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=BUNDLE -P "${repo}/cmake/ShuttleTool.cmake" RESULT_VARIABLE rc ERROR_VARIABLE log)
    if(rc EQUAL 0 OR EXISTS "${root}/out.tar" OR NOT log MATCHES "unsafe archive|unsupported tree")
      message(FATAL_ERROR "Unsafe bundle export ${log}")
    endif()
    file(REMOVE_RECURSE "${root}/files")
  endforeach()
endif()
file(REMOVE_RECURSE "${root}")
