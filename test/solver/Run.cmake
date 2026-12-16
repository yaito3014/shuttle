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
function(reject reason)
  execute_process(
    COMMAND ${configure} -B "${root}/bad" --fresh ${ARGN}
    RESULT_VARIABLE result
    ERROR_VARIABLE error
  )
  if(result EQUAL 0 OR NOT error MATCHES "${reason}")
    message(FATAL_ERROR "Expected ${reason}, got ${error}")
  endif()
endfunction()
reject("no compatible assignment" -DSHUTTLE_PIN_Codec=2.0)
reject("no compatible assignment" -DSHUTTLE_STRATEGY=GREEDY)
