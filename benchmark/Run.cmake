cmake_minimum_required(VERSION 3.24)
if(NOT count)
  set(count 250)
endif()
if(NOT count MATCHES "^[1-9][0-9]*$")
  message(FATAL_ERROR "Specify a positive package count")
endif()
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/shuttle-bench-${nonce}")
set(src "${CMAKE_CURRENT_LIST_DIR}")
string(REPEAT "/* prepared */\n" 256 payload)
file(WRITE "${root}/sample.h" "${payload}")
file(SHA256 "${root}/sample.h" pin)
file(SIZE "${root}/sample.h" size)
set(uri "${root}")
if(WIN32)
  set(uri "/${root}")
endif()
set(
  configure
  "${CMAKE_COMMAND}"
  -S
  "${src}"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${src}/../cmake/ShuttleProvider.cmake"
  "-Durl=file://${uri}/sample.h"
  "-Dpin=${pin}"
  "-Dcount=${count}"
)
function(measure phase)
  string(TIMESTAMP start "%s%f" UTC)
  execute_process(COMMAND ${configure} -B "${root}/build" OUTPUT_QUIET COMMAND_ERROR_IS_FATAL ANY)
  string(TIMESTAMP end "%s%f" UTC)
  math(EXPR total "(${end}-${start})/1000")
  include("${root}/build/metrics.cmake")
  message(STATUS "${phase} count=${count} configure_ms=${total} first_ms=${initial} repeat_us=${lookup}")
  if((max_ms AND total GREATER max_ms) OR (max_us AND lookup GREATER max_us))
    message(FATAL_ERROR "Regression budget exceeded")
  endif()
endfunction()
measure(clean)
measure(warm)
file(GLOB_RECURSE copies "${root}/build/_shuttle/work/*/sample.h")
set(bytes 0)
foreach(path IN LISTS copies)
  file(SIZE "${path}" length)
  math(EXPR bytes "${bytes}+${length}")
endforeach()
math(EXPR expected "${count}*${size}")
if(NOT bytes EQUAL expected)
  message(FATAL_ERROR "Unexpected private source size ${bytes}, expected ${expected}")
endif()
list(APPEND configure "-DSHUTTLE_CACHE_DIR=${root}/concurrent")
set(worker "${src}/../test/common/ConfigureWorker.cmake")
string(TIMESTAMP start "%s%f" UTC)
execute_process(
  COMMAND "${CMAKE_COMMAND}" "-Dconfigure=${configure}" "-Dbuild=${root}/first" -P "${worker}"
  COMMAND "${CMAKE_COMMAND}" "-Dconfigure=${configure}" "-Dbuild=${root}/second" -P "${worker}"
  COMMAND_ERROR_IS_FATAL ANY
)
string(TIMESTAMP end "%s%f" UTC)
math(EXPR elapsed "(${end}-${start})/1000")
file(GLOB entries "${root}/concurrent/sources/*")
list(LENGTH entries n)
if(NOT n EQUAL 1)
  message(FATAL_ERROR "Expected a single prepared entry")
endif()
message(STATUS "private_bytes=${bytes} shared_bytes=${size} concurrent_ms=${elapsed} entries=${n}")
file(REMOVE_RECURSE "${root}")
