cmake_minimum_required(VERSION 3.24)
set(root "${CMAKE_CURRENT_BINARY_DIR}/graph space")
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
