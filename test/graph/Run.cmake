cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/graph space-${nonce}")
file(COPY "${repo}/example/use_provider/" DESTINATION "${root}")
set(tool "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}")
set(script "${repo}/cmake/ShuttleTool.cmake")
execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=PLAN -P "${script}" ERROR_VARIABLE plan COMMAND_ERROR_IS_FATAL ANY)
string(
  JSON version
  GET "${plan}"
  packages
  viewer
  requires
  codec
  version
)
if(NOT version STREQUAL "1" OR EXISTS "${root}/CMakeCache.txt")
  message(FATAL_ERROR "Invalid plan")
endif()

file(READ "${root}/workspace.json" initial)
function(reject data pattern)
  file(WRITE "${root}/workspace.json" "${data}")
  execute_process(COMMAND ${tool} -DSHUTTLE_ACTION=PLAN -P "${script}" RESULT_VARIABLE status ERROR_VARIABLE reason)
  file(WRITE "${root}/workspace.json" "${initial}")
  if(status EQUAL 0 OR NOT reason MATCHES "${pattern}")
    message(FATAL_ERROR "Expected ${pattern}, got ${reason}")
  endif()
endfunction()
string(JSON cycle SET "${initial}" packages codec requires [[{"viewer":{}}]])
reject("${cycle}" "declared dependency cycle")
string(JSON bad SET "${initial}" packages codec version [["2.0"]])
reject("${bad}" "incompatible declared version")
string(JSON bad SET "${initial}" packages left [[{"path":"codec","requires":{"codec":{"options":["FLAG=ON"]}}}]])
string(JSON bad SET "${bad}" packages right [[{"path":"codec","requires":{"codec":{"options":["FLAG=OFF"]}}}]])
reject("${bad}" "conflicting option")

string(JSON bad SET "${initial}" packages codec aliases [=[["Valid", 123]]=])
reject("${bad}" "codec.aliases")
string(JSON bad SET "${initial}" packages codec requires [[{"viewer":{"exact":true}}]])
reject("${bad}" "exact requires a version")
string(JSON bad SET "${initial}" packages codec requires [[{"viewer":{"components":[false]}}]])
reject("${bad}" "invalid string")
string(JSON bad SET "${initial}" packages codec requires [[{"viewer":{"version":1}}]])
reject("${bad}" "version must be a JSON STRING")

set(configure "${CMAKE_COMMAND}" -S "${root}" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}")
execute_process(COMMAND ${configure} -B "${root}/strict" -DSHUTTLE_RESOLUTION=STRICT COMMAND_ERROR_IS_FATAL ANY)
file(READ "${root}/viewer/dependencies.json" viewer)
string(JSON dynamic REMOVE "${viewer}" packages viewer requires)
file(WRITE "${root}/viewer/dependencies.json" "${dynamic}")
execute_process(COMMAND ${configure} -B "${root}/planned" -DSHUTTLE_RESOLUTION=PLANNED COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND ${configure} -B "${root}/strict" RESULT_VARIABLE status ERROR_VARIABLE reason)
file(WRITE "${root}/viewer/dependencies.json" "${viewer}")
if(status EQUAL 0 OR NOT reason MATCHES "undeclared dependency viewer -> codec")
  message(FATAL_ERROR "Missing edge was accepted: ${reason}")
endif()

set(lock "${root}/graph.lock.json")
list(APPEND configure "-DSHUTTLE_GRAPH_LOCK=${lock}" -DSHUTTLE_RESOLUTION=STRICT)
execute_process(COMMAND ${configure} -B "${root}/record" -DSHUTTLE_GRAPH_ACTION=CREATE COMMAND_ERROR_IS_FATAL ANY)
file(READ "${lock}" graph)
string(JSON origin GET "${graph}" packages codec origin)
if(NOT origin STREQUAL "WORKSPACE")
  message(FATAL_ERROR "Missing selection")
endif()

execute_process(COMMAND ${configure} -B "${root}/replay" COMMAND_ERROR_IS_FATAL ANY)
# CMake decodes a JSON number and its quoted spelling to the same string.
# A lock must preserve both value and type.
string(JSON wrong_type SET "${graph}" schema [["1"]])
file(WRITE "${lock}" "${wrong_type}")
execute_process(COMMAND ${configure} -B "${root}/replay" RESULT_VARIABLE status ERROR_VARIABLE reason)
file(WRITE "${lock}" "${graph}")
if(status EQUAL 0 OR NOT reason MATCHES "graph.schema")
  message(FATAL_ERROR "Expected a typed schema divergence, got ${reason}")
endif()
file(SHA256 "${lock}" before)
execute_process(COMMAND ${configure} -B "${root}/record" -DBUILD_SHARED_LIBS=ON RESULT_VARIABLE result ERROR_VARIABLE reason)
if(result EQUAL 0 OR NOT reason MATCHES "context.BUILD_SHARED_LIBS")
  message(FATAL_ERROR "Graph update was not one-shot: ${reason}")
endif()
execute_process(COMMAND ${configure} -B "${root}/record" -DSHUTTLE_GRAPH_ACTION=DIFF OUTPUT_VARIABLE diff COMMAND_ERROR_IS_FATAL ANY)
file(SHA256 "${lock}" after)
if(NOT diff MATCHES "context.BUILD_SHARED_LIBS" OR NOT before STREQUAL after)
  message(FATAL_ERROR "Expected a read-only graph diff")
endif()
foreach(prefix IN ITEMS first second)
  file(COPY "${repo}/test/common/native_prefix/" DESTINATION "${root}/${prefix}")
  set(
    native
    "${CMAKE_COMMAND}"
    -S
    "${repo}/test/common/installed"
    "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
    "-DShuttleNative_DIR=${root}/${prefix}"
    "-DSHUTTLE_GRAPH_LOCK=${root}/native.json"
    -DSHUTTLE_LOCK_INSTALLED=VERIFY
  )
  if(prefix STREQUAL "first")
    execute_process(COMMAND ${native} -B "${root}/native-a" -DSHUTTLE_GRAPH_ACTION=CREATE COMMAND_ERROR_IS_FATAL ANY)
  else()
    execute_process(COMMAND ${native} -B "${root}/native-b" RESULT_VARIABLE result ERROR_VARIABLE reason)
    if(result EQUAL 0 OR NOT reason MATCHES "lock divergence")
      message(FATAL_ERROR "Accepted changed installed prefix: ${reason}")
    endif()
  endif()
endforeach()
set(
  diamond
  "${CMAKE_COMMAND}"
  -S
  "${repo}/test/common/options"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  "-DSHUTTLE_GRAPH_LOCK=${root}/diamond.json"
)
execute_process(COMMAND ${diamond} -B "${root}/forward" -DSHUTTLE_GRAPH_ACTION=CREATE COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND ${diamond} -B "${root}/backward" -Dfixture_case=Reverse COMMAND_ERROR_IS_FATAL ANY)
file(REMOVE_RECURSE "${root}")
