include_guard(GLOBAL)
include("${CMAKE_CURRENT_LIST_DIR}/shuttle/GitRefs.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/shuttle/Json.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/shuttle/Workspace.cmake")

function(_shuttle_cli_plugin_catalog out)
  set(
    ${out}
    [[{
      "conan": {"repository": "https://github.com/yaito3014/shuttle-conan.git", "entry": "ShuttleConan.cmake"},
      "vcpkg": {"repository": "https://github.com/yaito3014/shuttle-vcpkg.git", "entry": "ShuttleVcpkg.cmake"}
    }]]
    PARENT_SCOPE
  )
endfunction()

function(_shuttle_cli_plugin_root out)
  if(NOT "$ENV{SHUTTLE_PLUGIN_DIR}" STREQUAL "")
    set(root "$ENV{SHUTTLE_PLUGIN_DIR}")
  elseif(CMAKE_HOST_WIN32 AND NOT "$ENV{LOCALAPPDATA}" STREQUAL "")
    set(root "$ENV{LOCALAPPDATA}/Shuttle/plugins")
  elseif(NOT "$ENV{XDG_DATA_HOME}" STREQUAL "")
    set(root "$ENV{XDG_DATA_HOME}/shuttle/plugins")
  elseif(NOT "$ENV{HOME}" STREQUAL "")
    set(root "$ENV{HOME}/.local/share/shuttle/plugins")
  else()
    set(root "")
  endif()
  cmake_path(SET root NORMALIZE "${root}")
  if(NOT IS_ABSOLUTE "${root}" OR root MATCHES ";")
    if(ARGV1 STREQUAL "OPTIONAL")
      set(${out} "" PARENT_SCOPE)
      return()
    endif()
    message(FATAL_ERROR "Shuttle: set SHUTTLE_PLUGIN_DIR to an absolute path without semicolons")
  endif()
  set(${out} "${root}" PARENT_SCOPE)
endfunction()

function(_shuttle_cli_plugin_definition out name)
  _shuttle_cli_plugin_catalog(catalog)
  string(JSON definition ERROR_VARIABLE missing GET "${catalog}" "${name}")
  if(missing)
    message(FATAL_ERROR "Shuttle: unknown built-in plugin '${name}'. Run shuttle plugin list --available.")
  endif()
  set(${out} "${definition}" PARENT_SCOPE)
endfunction()

function(_shuttle_cli_plugin_ref out_name out_tag reference)
  set(version "v[0-9]+[.][0-9]+[.][0-9]+")
  set(expected "NAME@vMAJOR.MINOR.PATCH")
  if(ARGV3 STREQUAL "ALLOW_LATEST")
    string(APPEND version "|latest")
    string(APPEND expected " or NAME@latest")
  endif()
  if(NOT reference MATCHES "^([a-z][a-z0-9_-]*)@(${version})$")
    message(FATAL_ERROR "Shuttle: expected ${expected}, got '${reference}'")
  endif()
  set(${out_name} "${CMAKE_MATCH_1}" PARENT_SCOPE)
  set(${out_tag} "${CMAKE_MATCH_2}" PARENT_SCOPE)
endfunction()

function(_shuttle_cli_plugin_read_pin out install entry reference)
  if(NOT EXISTS "${install}")
    message(FATAL_ERROR "Shuttle: plugin ${reference} is not installed. Run shuttle plugin install ${reference}.")
  endif()
  if(NOT EXISTS "${install}/commit" OR IS_DIRECTORY "${install}/commit" OR NOT EXISTS "${install}/source/${entry}" OR IS_DIRECTORY "${install}/source/${entry}")
    message(FATAL_ERROR "Shuttle: incomplete installation of plugin ${reference} at ${install}")
  endif()
  file(READ "${install}/commit" pin)
  string(STRIP "${pin}" pin)
  _shuttle_check_commit("${pin}" "${reference}")
  set(${out} "${pin}" PARENT_SCOPE)
endfunction()

function(_shuttle_cli_plugin_lookup out_path out_pin name tag)
  _shuttle_cli_plugin_definition(definition "${name}")
  string(JSON entry GET "${definition}" entry)
  _shuttle_cli_plugin_root(root)
  set(install "${root}/${name}/${tag}")
  _shuttle_cli_plugin_read_pin(pin "${install}" "${entry}" "${name}@${tag}")
  set(${out_path} "${install}/source/${entry}" PARENT_SCOPE)
  set(${out_pin} "${pin}" PARENT_SCOPE)
endfunction()

function(_shuttle_cli_plugin_workspace_state out root workspace)
  file(REAL_PATH "${workspace}" workspace BASE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
  if(EXISTS "${root}")
    file(REAL_PATH "${root}" root)
  endif()
  set(state "${root}/workspaces")
  if(EXISTS "${state}")
    file(REAL_PATH "${state}" state)
  elseif(IS_SYMLINK "${state}")
    set(${out} "" PARENT_SCOPE)
    return()
  endif()

  set(checkout "${workspace}")
  set(ancestor "${workspace}")
  while(TRUE)
    set(git "${ancestor}/.git")
    if(EXISTS "${git}/HEAD" OR (EXISTS "${git}" AND NOT IS_DIRECTORY "${git}"))
      set(checkout "${ancestor}")
      break()
    endif()
    cmake_path(GET ancestor PARENT_PATH parent)
    if(ancestor STREQUAL parent)
      break()
    endif()
    set(ancestor "${parent}")
  endwhile()
  cmake_path(IS_PREFIX checkout "${state}" NORMALIZE inside)
  if(inside)
    set(${out} "" PARENT_SCOPE)
    return()
  endif()
  string(SHA256 key "${workspace}")
  set(${out} "${state}/${key}" PARENT_SCOPE)
endfunction()

function(_shuttle_cli_workspace_plugins out)
  set(${out} "" PARENT_SCOPE)
  set(workspace "")
  if(DEFINED SHUTTLE_WORKSPACE)
    set(workspace "${SHUTTLE_WORKSPACE}")
  elseif(SHUTTLE_AUTO_WORKSPACE)
    _shuttle_discover_workspace(workspace OPTIONAL)
  endif()
  _shuttle_cli_plugin_root(root OPTIONAL)
  if(NOT root OR NOT workspace OR NOT IS_DIRECTORY "${root}/workspaces")
    return()
  endif()
  _shuttle_cli_plugin_workspace_state(prefix "${root}" "${workspace}")
  if(NOT prefix)
    return()
  endif()
  set(paths)
  _shuttle_cli_plugin_catalog(catalog)
  _shuttle_manifest_keys(names "${catalog}")
  foreach(name IN LISTS names)
    set(record "${prefix}.${name}")
    if(name IN_LIST _SHUTTLE_CLI_PLUGIN_NAMES OR NOT EXISTS "${record}")
      continue()
    endif()
    if(IS_SYMLINK "${record}" OR IS_DIRECTORY "${record}")
      message(FATAL_ERROR "Shuttle: invalid plugin selection at ${record}")
    endif()
    file(READ "${record}" selection)
    string(STRIP "${selection}" selection)
    if(NOT selection MATCHES "^(v[0-9]+[.][0-9]+[.][0-9]+) ([0-9a-fA-F]+)$")
      message(FATAL_ERROR "Shuttle: invalid plugin selection at ${record}")
    endif()
    set(tag "${CMAKE_MATCH_1}")
    set(approved "${CMAKE_MATCH_2}")
    _shuttle_cli_plugin_lookup(path pin "${name}" "${tag}")
    if(NOT pin STREQUAL approved)
      message(FATAL_ERROR "Shuttle: plugin ${name}@${tag} changed from ${approved} to ${pin}. Review it and run shuttle plugin use ${name}@${tag} again.")
    endif()
    list(APPEND paths "${path}")
  endforeach()
  set(${out} "${paths}" PARENT_SCOPE)
endfunction()

function(_shuttle_cli_plugin_git out stage git)
  execute_process(COMMAND ${git} ${ARGN} RESULT_VARIABLE status OUTPUT_VARIABLE output ERROR_VARIABLE error OUTPUT_STRIP_TRAILING_WHITESPACE)
  if(NOT status STREQUAL "0")
    file(REMOVE_RECURSE "${stage}")
    message(FATAL_ERROR "Shuttle: Git failed during plugin installation (${status}): ${error}")
  endif()
  set(${out} "${output}" PARENT_SCOPE)
endfunction()

function(
  _shuttle_cli_plugin_latest
  out_tag
  out_object
  git
  repository
  name
)
  execute_process(
    COMMAND ${git} ls-remote --tags --refs -- "${repository}" "refs/tags/v*"
    RESULT_VARIABLE status
    OUTPUT_VARIABLE advertised
    ERROR_QUIET
  )
  if(NOT status STREQUAL "0")
    message(FATAL_ERROR "Shuttle: cannot list release tags for ${name}. Check repository access.")
  endif()
  set(component "(0|[1-9][0-9]*)")
  string(REGEX MATCHALL "[0-9a-f]+\trefs/tags/v${component}[.]${component}[.]${component}\n" releases "${advertised}\n")
  if(NOT releases)
    message(FATAL_ERROR "Shuttle: no stable release tags for ${name}")
  endif()
  set(tags)
  foreach(release IN LISTS releases)
    string(REGEX MATCH "^([0-9a-f]+)\trefs/tags/(v[0-9.]+)" matched "${release}")
    set("object_${CMAKE_MATCH_2}" "${CMAKE_MATCH_1}")
    list(APPEND tags "${CMAKE_MATCH_2}")
  endforeach()
  # Git version sorting honors user-configured suffixes.
  list(SORT tags COMPARE NATURAL ORDER DESCENDING)
  list(GET tags 0 tag)
  set(${out_tag} "${tag}" PARENT_SCOPE)
  set(${out_object} "${object_${tag}}" PARENT_SCOPE)
endfunction()

function(
  _shuttle_cli_plugin_install
  out_tag
  out_pin
  name
  tag
  root
)
  _shuttle_cli_plugin_definition(definition "${name}")
  string(JSON entry GET "${definition}" entry)
  string(JSON repository GET "${definition}" repository)
  set(object "")
  if(tag STREQUAL "latest")
    find_package(Git REQUIRED QUIET)
    _shuttle_git_command(git)
    _shuttle_cli_plugin_latest(tag object "${git}" "${repository}" "${name}")
  endif()

  set(${out_tag} "${tag}" PARENT_SCOPE)
  set(reference "${name}@${tag}")
  set(install "${root}/${name}/${tag}")
  file(LOCK "${install}.lock" GUARD FUNCTION TIMEOUT 180)
  if(EXISTS "${install}" OR IS_SYMLINK "${install}")
    _shuttle_cli_plugin_read_pin(pin "${install}" "${entry}" "${reference}")
    set(${out_pin} "${pin}" PARENT_SCOPE)
    message("Shuttle: ${reference} is already installed at ${pin}")
    return()
  endif()

  if(object STREQUAL "")
    find_package(Git REQUIRED QUIET)
    _shuttle_git_command(git)
    _shuttle_git_ref_object(object "${git}" "${reference}" "${repository}" "refs/tags/${tag}")
  endif()
  string(RANDOM LENGTH 16 nonce)
  set(stage "${root}/${name}/.stage-${nonce}")
  file(MAKE_DIRECTORY "${stage}")
  _shuttle_cli_plugin_git(unused "${stage}" "${git}" init --quiet --bare "${stage}/git")
  list(APPEND git -C "${stage}/git")
  _shuttle_cli_plugin_git(
    unused
    "${stage}"
    "${git}"
    fetch
    --quiet
    --depth=1
    --no-tags
    --no-recurse-submodules
    --
    "${repository}"
    "${object}"
  )
  _shuttle_cli_plugin_git(pin "${stage}" "${git}" rev-parse --verify "FETCH_HEAD^{commit}")
  _shuttle_check_commit("${pin}" "${reference}")
  _shuttle_cli_plugin_git(unused "${stage}" "${git}" archive --format=tar "--output=${stage}/source.tar" "${pin}")
  file(ARCHIVE_EXTRACT INPUT "${stage}/source.tar" DESTINATION "${stage}/entry/source")
  if(NOT EXISTS "${stage}/entry/source/${entry}" OR IS_DIRECTORY "${stage}/entry/source/${entry}" OR IS_SYMLINK "${stage}/entry/source/${entry}")
    file(REMOVE_RECURSE "${stage}")
    message(FATAL_ERROR "Shuttle: plugin ${reference} at ${pin} has no regular ${entry} entry file")
  endif()
  file(WRITE "${stage}/entry/commit" "${pin}\n")
  file(RENAME "${stage}/entry" "${install}" RESULT result)
  file(REMOVE_RECURSE "${stage}")
  if(NOT result STREQUAL "0")
    message(FATAL_ERROR "Shuttle: could not publish plugin ${reference} at ${install} (${result})")
  endif()
  set(${out_pin} "${pin}" PARENT_SCOPE)
  message("Shuttle: installed ${reference} at ${pin}")
endfunction()

function(_shuttle_cli_plugin_use reference)
  _shuttle_cli_plugin_ref(name version "${reference}" ALLOW_LATEST)
  _shuttle_discover_workspace(workspace)
  _shuttle_cli_plugin_root(root)
  _shuttle_cli_plugin_workspace_state(prefix "${root}" "${workspace}")
  if(NOT prefix)
    message(FATAL_ERROR "Shuttle: the plugin selection must be stored outside the workspace and its Git checkout. Set SHUTTLE_PLUGIN_DIR.")
  endif()
  _shuttle_cli_plugin_install(tag pin "${name}" "${version}" "${root}")

  string(RANDOM LENGTH 16 nonce)
  set(staged "${prefix}.${name}.${nonce}")
  file(WRITE "${staged}" "${tag} ${pin}\n")
  file(RENAME "${staged}" "${prefix}.${name}" RESULT result)
  if(NOT result STREQUAL "0")
    file(REMOVE "${staged}")
    message(FATAL_ERROR "Shuttle: could not save plugin selection for ${workspace} (${result})")
  endif()
  message("Shuttle: using ${name}@${tag} at ${pin} in ${workspace}")
endfunction()

function(_shuttle_cli_plugin_list)
  _shuttle_cli_plugin_catalog(catalog)
  _shuttle_manifest_keys(names "${catalog}")
  set(available FALSE)
  if(ARGC EQUAL 1 AND ARGV0 STREQUAL "--available")
    set(available TRUE)
  else()
    _shuttle_cli_plugin_root(root)
  endif()
  set(output "")
  foreach(name IN LISTS names)
    if(available)
      string(JSON repository GET "${catalog}" "${name}" repository)
      string(APPEND output "${name} ${repository}\n")
      continue()
    endif()
    string(JSON entry GET "${catalog}" "${name}" entry)
    file(GLOB tags LIST_DIRECTORIES TRUE RELATIVE "${root}/${name}" "${root}/${name}/v*")
    foreach(tag IN LISTS tags)
      if(tag MATCHES "^v[0-9]+[.][0-9]+[.][0-9]+$")
        _shuttle_cli_plugin_read_pin(pin "${root}/${name}/${tag}" "${entry}" "${name}@${tag}")
        string(APPEND output "${name}@${tag} ${pin}\n")
      endif()
    endforeach()
  endforeach()
  if(output STREQUAL "")
    set(output "No installed Shuttle plugins.")
  else()
    string(STRIP "${output}" output)
  endif()
  execute_process(COMMAND "${CMAKE_COMMAND}" -E echo "${output}" COMMAND_ERROR_IS_FATAL ANY)
endfunction()

function(_shuttle_cli_plugin_install_exact reference)
  _shuttle_cli_plugin_ref(name tag "${reference}")
  _shuttle_cli_plugin_root(root)
  _shuttle_cli_plugin_install(tag pin "${name}" "${tag}" "${root}")
endfunction()

function(_shuttle_cli_plugin_command)
  include("${CMAKE_CURRENT_FUNCTION_LIST_DIR}/cli/Command.cmake")
  set(
    forms
    "install <NAME@vMAJOR.MINOR.PATCH>"
    _shuttle_cli_plugin_install_exact
    "Download an exact release and pin its Git commit."
    "list"
    _shuttle_cli_plugin_list
    "List installed releases and their pinned commits."
    "list --available"
    _shuttle_cli_plugin_list
    "List built-in plugin shortcuts and their repositories."
    "use <NAME@vMAJOR.MINOR.PATCH>"
    _shuttle_cli_plugin_use
    "Install and activate an exact release for the current workspace."
    "use <NAME@latest>"
    _shuttle_cli_plugin_use
    "Install and activate the highest stable release for the current workspace."
  )
  _cmake_cli_dispatch("shuttle plugin" 5 "${forms}")
endfunction()
