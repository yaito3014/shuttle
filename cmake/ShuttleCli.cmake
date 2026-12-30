# Invoked as cmake -P shuttle.cmake -- <command> [arguments...].
set(command "${CMAKE_ARGV4}")
if(NOT CMAKE_ARGV3 STREQUAL "--" OR CMAKE_ARGC LESS 5 OR command MATCHES "^(-h|--help|help)$")
  message(
    [=[Usage:
  shuttle --version
  shuttle init
  shuttle plugin install NAME@vMAJOR.MINOR.PATCH
  shuttle plugin use NAME@vMAJOR.MINOR.PATCH | NAME@latest
  shuttle plugin unuse NAME
  shuttle plugin list [--available]
  shuttle configure [--plugin NAME@TAG] [CMake configure arguments]
  shuttle plan | lock | update | verify | prefetch | bundle [--plugin NAME@TAG] [-DNAME=value ...]
  shuttle cache status | verify | repair [--plugin NAME@TAG] [-DNAME=value ...]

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

if(command STREQUAL "plugin")
  include("${CMAKE_CURRENT_LIST_DIR}/ShuttlePluginCli.cmake")
  _shuttle_cli_plugin_command()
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

include("${CMAKE_CURRENT_LIST_DIR}/cli/Command.cmake")
set(args "")
_cmake_cli_append_argument(args "${CMAKE_COMMAND}")
set(plugin_names)
set(plugin_paths)
while(first LESS CMAKE_ARGC)
  _cmake_cli_read_option(reference next "${first}" --plugin "a plugin reference")
  if(next GREATER first)
    include("${CMAKE_CURRENT_LIST_DIR}/ShuttlePluginCli.cmake")
    _shuttle_cli_plugin_ref(name tag "${reference}")
    _shuttle_cli_plugin_lookup(path pin "${name}" "${tag}")
    if(name IN_LIST plugin_names AND NOT path IN_LIST plugin_paths)
      message(FATAL_ERROR "Shuttle: select one version of plugin ${name} per invocation")
    endif()
    list(APPEND plugin_names "${name}")
    list(APPEND plugin_paths "${path}")
    set(first "${next}")
  else()
    set(arg "${CMAKE_ARGV${first}}")
    if(DEFINED action AND NOT arg MATCHES "^(-D[^=]+=|--log-level=[A-Za-z]+$)")
      message(FATAL_ERROR "Shuttle: expected -DNAME=value, --log-level=LEVEL or --plugin NAME@TAG, got '${arg}'")
    endif()
    _cmake_cli_append_argument(args "${arg}")
    math(EXPR first "${first}+1")
  endif()
endwhile()

if(plugin_paths)
  _cmake_cli_append_argument(args "-D_SHUTTLE_CLI_PLUGINS:INTERNAL=${plugin_paths}")
elseif(command STREQUAL "configure")
  # Normal CMake regeneration uses the build's selection. A CLI configure
  # call makes its own selection without altering explicit SHUTTLE_PLUGINS.
  _cmake_cli_append_argument(args "-U_SHUTTLE_CLI_PLUGINS")
endif()
_cmake_cli_append_argument(args "-D_SHUTTLE_CLI_PLUGIN_NAMES:INTERNAL=${plugin_names}")

if(command STREQUAL "configure")
  _cmake_cli_append_argument(args -C)
  _cmake_cli_append_argument(args "${CMAKE_SCRIPT_MODE_FILE}")
else()
  _cmake_cli_append_argument(args -DSHUTTLE_AUTO_WORKSPACE=ON)
  _cmake_cli_append_argument(args "-DSHUTTLE_ACTION=${action}")
  _cmake_cli_append_argument(args -P)
  _cmake_cli_append_argument(args "${CMAKE_CURRENT_LIST_DIR}/ShuttleTool.cmake")
endif()
_cmake_cli_execute("${args}")
