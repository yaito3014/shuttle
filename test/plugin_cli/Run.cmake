cmake_minimum_required(VERSION 3.24)
find_package(Git REQUIRED)
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/plugin cli ${nonce}")
set(src "${CMAKE_CURRENT_LIST_DIR}")
set(cli "${CMAKE_COMMAND}" -P "${repo}/shuttle.cmake" --)
set(store "${root}/plugin store")
set(ENV{SHUTTLE_PLUGIN_DIR} "${store}")
set(work_dir "${root}/workspace")
file(MAKE_DIRECTORY "${root}/workspace")
file(COPY "${src}/CMakeLists.txt" "${src}/workspace.json" DESTINATION "${root}/workspace")

function(run_plugin_fixture_git directory)
  execute_process(
    COMMAND
      "${GIT_EXECUTABLE}" -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false -c tag.gpgSign=false -C "${directory}" ${ARGN}
    COMMAND_ERROR_IS_FATAL ANY
    OUTPUT_VARIABLE output
    OUTPUT_STRIP_TRAILING_WHITESPACE
  )
  set(git_output "${output}" PARENT_SCOPE)
endfunction()

function(run_plugin_cli expected_error)
  execute_process(COMMAND ${cli} ${ARGN} WORKING_DIRECTORY "${work_dir}" RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE error)
  if(expected_error)
    string(REGEX REPLACE "[ \t\r\n]+" " " error "${error}")
    if(result STREQUAL "0" OR NOT error MATCHES "${expected_error}")
      message(FATAL_ERROR "Expected '${expected_error}' from ${ARGN}, got '${output}${error}'")
    endif()
  elseif(NOT result STREQUAL "0")
    message(FATAL_ERROR "Shuttle ${ARGN} failed: ${output}${error}")
  endif()
  set(cli_output "${output}${error}" PARENT_SCOPE)
endfunction()

run_plugin_fixture_git("${root}/workspace" init -q)
set(ENV{SHUTTLE_PLUGIN_DIR} "unused-relative-path")
run_plugin_cli("" plugin --help)
foreach(
  usage
  IN
  ITEMS
    "shuttle plugin install NAME@vMAJOR.MINOR.PATCH"
    "shuttle plugin list\n"
    "shuttle plugin list --available"
    "shuttle plugin use NAME@vMAJOR.MINOR.PATCH"
    "shuttle plugin use NAME@latest"
    "shuttle plugin unuse NAME\n"
)
  string(FIND "${cli_output}" "${usage}" found)
  if(found LESS 0)
    message(FATAL_ERROR "Plugin help is missing '${usage}': ${cli_output}")
  endif()
endforeach()
run_plugin_cli("Shuttle: invalid arguments for shuttle plugin. Run shuttle plugin --help" plugin list --available --extra)
run_plugin_cli("" plugin list --available)
string(STRIP "${cli_output}" available)
if(NOT available STREQUAL "conan https://github.com/yaito3014/shuttle-conan.git\nvcpkg https://github.com/yaito3014/shuttle-vcpkg.git")
  message(FATAL_ERROR "Unexpected available plugins: ${cli_output}")
endif()
set(ENV{SHUTTLE_PLUGIN_DIR} "${store}")
run_plugin_cli("" plugin list)
if(EXISTS "$ENV{SHUTTLE_PLUGIN_DIR}")
  message(FATAL_ERROR "Listing created the plugin store")
endif()

set(index 0)
foreach(name IN ITEMS conan vcpkg)
  if(name STREQUAL "conan")
    set(entry ShuttleConan)
    set(tag v0.1.1)
  else()
    set(entry ShuttleVcpkg)
    set(tag v0.1.0)
  endif()
  set(upstream "${root}/${name}")
  file(MAKE_DIRECTORY "${upstream}")
  configure_file("${src}/Plugin.cmake.in" "${upstream}/${entry}.cmake" @ONLY)
  file(WRITE "${upstream}/Marker.cmake" "set(fixture_marker original)\n")
  run_plugin_fixture_git("${upstream}" init -q)
  run_plugin_fixture_git("${upstream}" add .)
  run_plugin_fixture_git("${upstream}" commit -qm fixture)
  if(name STREQUAL "conan")
    run_plugin_fixture_git(
      "${upstream}"
      tag
      -a
      "${tag}"
      -m
      fixture
    )
  else()
    run_plugin_fixture_git("${upstream}" tag "${tag}")
  endif()
  run_plugin_fixture_git("${upstream}" rev-parse HEAD)
  set(${name}_commit "${git_output}")
  set(ENV{GIT_CONFIG_KEY_${index}} "url.${upstream}.insteadOf")
  set(ENV{GIT_CONFIG_VALUE_${index}} "https://github.com/yaito3014/shuttle-${name}.git")
  math(EXPR index "${index}+1")
endforeach()
set(ENV{GIT_CONFIG_COUNT} "${index}")

run_plugin_cli("unknown built-in plugin" plugin install other@v0.1.0)
run_plugin_cli("expected NAME@vMAJOR.MINOR.PATCH" plugin install conan@latest)
run_plugin_cli("not installed" plan --plugin conan@v0.1.1)
run_plugin_cli("cannot resolve refs/tags/v9.9.9" plugin use conan@v9.9.9)
run_plugin_cli("cannot resolve refs/tags/v9.9.9" plugin install conan@v9.9.9)
run_plugin_cli("" plugin install conan@v0.1.1)
run_plugin_cli("" plugin install vcpkg@v0.1.0)

file(WRITE "${root}/conan/Marker.cmake" "set(fixture_marker alternate)\n")
run_plugin_fixture_git("${root}/conan" add Marker.cmake)
run_plugin_fixture_git("${root}/conan" commit -qm moved)
run_plugin_fixture_git("${root}/conan" tag -f v0.1.1)
run_plugin_cli("" plugin install conan@v0.1.1)
run_plugin_cli("" plugin list)
if(NOT cli_output MATCHES "conan@v0[.]1[.]1 ${conan_commit}" OR NOT cli_output MATCHES "vcpkg@v0[.]1[.]0 ${vcpkg_commit}" OR cli_output MATCHES "v9[.]9[.]9")
  message(FATAL_ERROR "Unexpected plugin list: ${cli_output}")
endif()

run_plugin_cli("unregistered REGISTRY plugin conan" plan)
run_plugin_cli("Shuttle: expected a plugin reference after --plugin" plan --plugin)
set(plugins --plugin conan@v0.1.1 --plugin=vcpkg@v0.1.0)
run_plugin_cli("" plan ${plugins})
if(NOT cli_output MATCHES "ConanFixture" OR NOT cli_output MATCHES "VcpkgFixture")
  message(FATAL_ERROR "Expected both registries in the plan: ${cli_output}")
endif()

set(build "${root}/build")
run_plugin_cli("" configure -B "${build}" ${plugins})
execute_process(
  COMMAND "${CMAKE_COMMAND}" -S "${root}/workspace" -B "${build}"
  COMMAND_ERROR_IS_FATAL ANY
)
run_plugin_cli("unregistered REGISTRY plugin conan" configure -B "${build}")
run_plugin_cli("" configure -B "${build}" ${plugins})

run_plugin_fixture_git("${root}/conan" tag v0.2.0)
run_plugin_cli("" plugin install conan@v0.2.0)
run_plugin_cli("" plugin use conan@v0.1.1)
run_plugin_cli("unregistered REGISTRY plugin vcpkg" plan)
run_plugin_cli("" plan --plugin vcpkg@v0.1.0)
run_plugin_cli("unregistered REGISTRY plugin vcpkg" plan)

set(work_dir "${root}/workspace/nested")
file(MAKE_DIRECTORY "${work_dir}")
run_plugin_cli("" plugin use vcpkg@v0.1.0)
run_plugin_cli("" plan)

file(GLOB workspace_contents RELATIVE "${root}/workspace" "${root}/workspace/*" "${root}/workspace/.*")
if(NOT workspace_contents STREQUAL ".git;CMakeLists.txt;nested;workspace.json")
  message(FATAL_ERROR "Unexpected workspace files: ${workspace_contents}")
endif()

set(work_dir "${root}/other")
file(MAKE_DIRECTORY "${work_dir}")
file(COPY "${src}/CMakeLists.txt" "${src}/workspace.json" DESTINATION "${work_dir}")
run_plugin_cli("unregistered REGISTRY plugin conan" plan)
run_plugin_cli("" plan "-DSHUTTLE_WORKSPACE=${root}/workspace")
run_plugin_cli(
  ""
  configure
  -S
  "${root}/workspace"
  -B
  "${root}/persistent"
)
run_plugin_cli(
  ""
  configure
  -S
  "${root}/workspace"
  -B
  "${root}/override"
  --plugin
  conan@v0.2.0
  -Dexpected_conan=alternate
)
run_plugin_cli(
  ""
  configure
  -S
  "${root}/workspace"
  -B
  "${root}/override"
  -Dexpected_conan=original
)

file(READ "${store}/conan/v0.2.0/commit" alternate_pin)
file(WRITE "${store}/conan/v0.1.1/commit" "${alternate_pin}")
run_plugin_cli("plugin conan@v0[.]1[.]1 changed from" plan "-DSHUTTLE_WORKSPACE=${root}/workspace")
file(WRITE "${store}/conan/v0.1.1/commit" "${conan_commit}\n")

set(work_dir "${root}/workspace")
run_plugin_cli("" plugin use conan@v0.2.0)
run_plugin_cli("" configure -B "${root}/persistent" -Dexpected_conan=alternate)

function(expect_plugin_list)
  run_plugin_cli("" plugin list)
  string(STRIP "${cli_output}" listed)
  list(JOIN ARGN "\n" expected)
  if(NOT listed STREQUAL expected)
    message(FATAL_ERROR "Expected the plugin list\n${expected}\ngot\n${listed}")
  endif()
endfunction()
string(STRIP "${alternate_pin}" alternate_commit)
set(old_conan "conan@v0.1.1 ${conan_commit}")
set(new_conan "conan@v0.2.0 ${alternate_commit}")
set(vcpkg "vcpkg@v0.1.0 ${vcpkg_commit}")
expect_plugin_list("${old_conan}" "${new_conan} (used)" "${vcpkg} (used)")
set(work_dir "${root}/workspace/nested")
expect_plugin_list("${old_conan}" "${new_conan} (used)" "${vcpkg} (used)")
set(work_dir "${root}/other")
expect_plugin_list("${old_conan}" "${new_conan}" "${vcpkg}")
run_plugin_cli("" plugin unuse conan)
if(NOT cli_output MATCHES "conan is not used in")
  message(FATAL_ERROR "Expected unuse without a selection to say so: ${cli_output}")
endif()
file(MAKE_DIRECTORY "${root}/outside")
set(work_dir "${root}/outside")
expect_plugin_list("${old_conan}" "${new_conan}" "${vcpkg}")
run_plugin_cli("no workspace.json" plugin unuse conan)

set(work_dir "${root}/workspace/nested")
run_plugin_cli("unknown built-in plugin" plugin unuse other)
run_plugin_cli("expected a plugin name without a version" plugin unuse conan@v0.2.0)
run_plugin_cli("" plugin unuse conan)
if(NOT cli_output MATCHES "stopped using conan in")
  message(FATAL_ERROR "Expected unuse to report the workspace: ${cli_output}")
endif()
expect_plugin_list("${old_conan}" "${new_conan}" "${vcpkg} (used)")
run_plugin_cli("unregistered REGISTRY plugin conan" plan)

file(WRITE "${store}/conan/v0.2.0/commit" "${conan_commit}\n")
run_plugin_cli("" plugin use conan@v0.2.0)
file(WRITE "${store}/conan/v0.2.0/commit" "${alternate_commit}\n")
expect_plugin_list("${old_conan}" "${new_conan} (used, but its commit changed from ${conan_commit})" "${vcpkg} (used)")
file(RENAME "${store}/conan/v0.2.0" "${root}/removed release")
expect_plugin_list("${old_conan}" "conan@v0.2.0 ${conan_commit} (used, but not installed)" "${vcpkg} (used)")
file(RENAME "${root}/removed release" "${store}/conan/v0.2.0")
file(GLOB selection "${store}/workspaces/*.conan")
file(WRITE "${selection}" "broken\n")
expect_plugin_list("${old_conan}" "${new_conan}" "conan (invalid selection, run shuttle plugin unuse conan)" "${vcpkg} (used)")
run_plugin_cli("invalid plugin selection" plan)
run_plugin_cli("" plugin unuse conan)
expect_plugin_list("${old_conan}" "${new_conan}" "${vcpkg} (used)")
set(work_dir "${root}/workspace")
run_plugin_cli("" plugin use conan@v0.2.0)

set(ENV{SHUTTLE_PLUGIN_DIR} "${root}/latest store")
run_plugin_fixture_git("${root}/conan" tag v0.9.0 "${conan_commit}")
run_plugin_fixture_git("${root}/conan" tag v0.10.0)
run_plugin_fixture_git("${root}/conan" tag v9.0.0-rc.1 "${conan_commit}")
run_plugin_fixture_git("${root}/conan" tag latest "${conan_commit}")
set(ENV{GIT_CONFIG_KEY_${index}} "versionsort.suffix")
set(ENV{GIT_CONFIG_VALUE_${index}} ".10")
math(EXPR config_count "${index}+1")
set(ENV{GIT_CONFIG_COUNT} "${config_count}")
run_plugin_cli("" plugin use conan@latest)
if(NOT cli_output MATCHES "using conan@v0[.]10[.]0 at ${alternate_commit}")
  message(FATAL_ERROR "Expected the highest stable tag and its commit: ${cli_output}")
endif()
run_plugin_cli("" plugin use vcpkg@v0.1.0)
if(NOT cli_output MATCHES "using vcpkg@v0[.]1[.]0 at ${vcpkg_commit}")
  message(FATAL_ERROR "Expected the exact tag to be installed and selected: ${cli_output}")
endif()

run_plugin_fixture_git("${root}/conan" tag v0.11.0 "${conan_commit}")
set(latest_build "${root}/latest build")
run_plugin_cli("" configure -B "${latest_build}" -Dexpected_conan=alternate)
run_plugin_cli("" plugin list)
if(NOT cli_output MATCHES "conan@v0[.]10[.]0 ${alternate_commit}" OR cli_output MATCHES "v0[.]11[.]0")
  message(FATAL_ERROR "Expected the workspace pin to remain installed: ${cli_output}")
endif()
run_plugin_cli("" plugin use conan@latest)
if(NOT cli_output MATCHES "using conan@v0[.]11[.]0 at ${conan_commit}")
  message(FATAL_ERROR "Expected an explicit use to refresh the selection: ${cli_output}")
endif()
run_plugin_fixture_git("${root}/vcpkg" tag -d v0.1.0)
run_plugin_fixture_git("${root}/vcpkg" tag v0.2.0-rc.1)
run_plugin_cli("no stable release tags" plugin use vcpkg@latest)
file(RENAME "${root}/conan" "${root}/conan unavailable")
run_plugin_cli("cannot list release tags" plugin use conan@latest)
run_plugin_cli("" configure -B "${latest_build}" -Dexpected_conan=original)
run_plugin_cli("" plugin use conan@v0.11.0)

set(ENV{SHUTTLE_PLUGIN_DIR} "${root}/workspace/store")
run_plugin_cli("outside the workspace" plugin use conan@v0.2.0)
file(REMOVE_RECURSE "${root}")
