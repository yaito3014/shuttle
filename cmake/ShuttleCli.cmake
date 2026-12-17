# Invoked as cmake -P shuttle.cmake -- <command> [arguments...].
set(command "${CMAKE_ARGV4}")
if(NOT CMAKE_ARGV3 STREQUAL "--" OR CMAKE_ARGC LESS 5 OR command MATCHES "^(-h|--help|help)$")
  message(
    [=[Usage:
  shuttle configure [CMake configure arguments]
  shuttle plan | lock | update | verify | prefetch | bundle [-DNAME=value ...]
  shuttle cache status | verify | repair [-DNAME=value ...]

Use --log-level=VERBOSE for progress or --log-level=DEBUG for decisions.
Configure discovers the workspace from the source directory.
Other commands start in the current directory. Override either with
-DSHUTTLE_WORKSPACE=/path/to/workspace. Use cmake --build to build.]=]
  )
  return()
endif()

set(first 5)
if(command STREQUAL "cache")
  set(first 6)
  if(CMAKE_ARGV5 STREQUAL "status")
    set(action CACHE_STATUS)
  elseif(CMAKE_ARGV5 STREQUAL "verify")
    set(action VERIFY_CACHE)
  elseif(CMAKE_ARGV5 STREQUAL "repair")
    set(action REPAIR)
  else()
    message(FATAL_ERROR "Shuttle: expected cache status, verify or repair")
  endif()
elseif(command STREQUAL "lock")
  set(action CREATE)
elseif(command MATCHES "^(plan|update|verify|prefetch|bundle)$")
  string(TOUPPER "${command}" action)
elseif(NOT command STREQUAL "configure")
  message(FATAL_ERROR "Shuttle: unknown command '${command}'. Run shuttle --help.")
endif()

set(args)
while(first LESS CMAKE_ARGC)
  set(arg "${CMAKE_ARGV${first}}")
  if(DEFINED action AND NOT arg MATCHES "^(-D[^=]+=|--log-level=[A-Za-z]+$)")
    message(FATAL_ERROR "Shuttle: expected -DNAME=value or --log-level=LEVEL, got '${arg}'")
  endif()
  string(REPLACE ";" "\\;" arg "${arg}")
  list(APPEND args "${arg}")
  math(EXPR first "${first}+1")
endwhile()

if(command STREQUAL "configure")
  execute_process(COMMAND "${CMAKE_COMMAND}" ${args} -C "${CMAKE_SCRIPT_MODE_FILE}" COMMAND_ERROR_IS_FATAL ANY)
else()
  execute_process(
    COMMAND "${CMAKE_COMMAND}" ${args} -DSHUTTLE_AUTO_WORKSPACE=ON "-DSHUTTLE_ACTION=${action}" -P "${CMAKE_CURRENT_LIST_DIR}/ShuttleTool.cmake"
    COMMAND_ERROR_IS_FATAL ANY
  )
endif()
