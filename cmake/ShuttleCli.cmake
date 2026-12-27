# Invoked as cmake -P shuttle.cmake -- <command> [arguments...].
set(command "${CMAKE_ARGV4}")
if(NOT CMAKE_ARGV3 STREQUAL "--" OR CMAKE_ARGC LESS 5 OR command MATCHES "^(-h|--help|help)$")
  message(
    [=[Usage:
  shuttle --version
  shuttle init
  shuttle configure [CMake configure arguments]
  shuttle plan | lock | update | verify | prefetch | bundle [-DNAME=value ...]
  shuttle cache status | verify | repair [-DNAME=value ...]

Use --log-level=VERBOSE for progress or --log-level=DEBUG for decisions.
Init creates workspace.json in the current directory.
Configure discovers the workspace from the source directory.
Plan, lock and other workspace commands start in the current directory.
Override workspace discovery with -DSHUTTLE_WORKSPACE=/path/to/workspace.
Use cmake --build to build.]=]
  )
  return()
endif()

if(command STREQUAL "--version")
  if(NOT CMAKE_ARGC EQUAL 5)
    message(FATAL_ERROR "Shuttle: --version takes no arguments")
  endif()
  include("${CMAKE_CURRENT_LIST_DIR}/ShuttleVersion.cmake")
  execute_process(COMMAND "${CMAKE_COMMAND}" -E echo "Shuttle ${SHUTTLE_VERSION}${SHUTTLE_VERSION_SUFFIX}" COMMAND_ERROR_IS_FATAL ANY)
  return()
endif()

if(command STREQUAL "init")
  if(NOT CMAKE_ARGC EQUAL 5)
    message(FATAL_ERROR "Shuttle: init takes no arguments")
  endif()
  foreach(name IN ITEMS workspace.json workspace.jsonc)
    set(path "${CMAKE_CURRENT_SOURCE_DIR}/${name}")
    if(EXISTS "${path}" OR IS_SYMLINK "${path}")
      message(FATAL_ERROR "Shuttle: ${path} already exists")
    endif()
  endforeach()

  set(manifest "${CMAKE_CURRENT_SOURCE_DIR}/workspace.json")
  string(RANDOM LENGTH 16 nonce)
  set(staged "${manifest}.${nonce}")
  file(
    WRITE "${staged}"
    [[{
  "$schema": "https://yaito3014.github.io/shuttle/latest/workspace-v2.json",
  "schema_version": 2,
  "dependencies": {}
}
]]
  )
  file(RENAME "${staged}" "${manifest}" RESULT result NO_REPLACE)
  # Older CMake versions can leave the staging name as a hard link.
  file(REMOVE "${staged}")
  if(NOT result STREQUAL "0")
    message(FATAL_ERROR "Shuttle: could not create ${manifest} (${result})")
  endif()
  message("Shuttle: created ${manifest}\nEdit its dependencies, then run shuttle configure -B build.")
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
