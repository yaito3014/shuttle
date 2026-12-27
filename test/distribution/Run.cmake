cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(work "${CMAKE_CURRENT_BINARY_DIR}/distribution-${nonce}")
file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}/../.." repo)
if(WIN32)
  set(launcher bin/shuttle.cmd)
  set(launchers "${launcher}" bin/shuttle.ps1)
  find_program(powershell NAMES powershell pwsh)
else()
  set(launcher bin/shuttle)
  set(launchers "${launcher}")
endif()

# Check the complete file list so that repository-only files cannot leak into a package.
file(GLOB_RECURSE sdk RELATIVE "${repo}" "${repo}/cmake/*.cmake" "${repo}/cmake/*.cmake.in" "${repo}/schemas/*.schema.json")
list(APPEND sdk LICENSE shuttle.cmake cmake/ShuttleConfigVersion.cmake)
list(TRANSFORM sdk PREPEND "share/Shuttle/")
function(check_install prefix expected)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" --install "${build}" --prefix "${prefix}" ${ARGN}
    COMMAND_ERROR_IS_FATAL ANY
  )
  file(GLOB_RECURSE actual RELATIVE "${prefix}" "${prefix}/*")
  list(SORT expected)
  if(NOT actual STREQUAL expected)
    message(FATAL_ERROR "Unexpected installation at ${prefix}\nExpected ${expected}\nFound ${actual}")
  endif()
endfunction()

check_install("${work}/sdk" "${sdk}" --component SDK)
check_install("${work}/cli" "${launchers}" --component CLI)
check_install("${work}/prefix" "${sdk};${launchers}")
check_install("${work}/docs" "share/Shuttle/docs/Installed.md" --component Docs)

set(cli_version "${expected_version}${version_suffix}")
if(NOT cli_version MATCHES "^[0-9]+[.][0-9]+[.][0-9]+(-dev)?$")
  message(FATAL_ERROR "Invalid Shuttle CLI version: '${cli_version}'")
endif()

function(check_version)
  execute_process(COMMAND ${ARGN} --version WORKING_DIRECTORY "${work}" OUTPUT_VARIABLE output ERROR_VARIABLE error RESULT_VARIABLE result)
  if(NOT result STREQUAL "0" OR NOT output STREQUAL "Shuttle ${cli_version}\n" OR NOT error STREQUAL "")
    message(FATAL_ERROR "Expected Shuttle ${cli_version} from ${ARGN} --version, got exit code ${result} and output: ${output}${error}")
  endif()
endfunction()

check_version("${repo}/${launcher}")
check_version("${CMAKE_COMMAND}" -P "${work}/sdk/share/Shuttle/shuttle.cmake" --)

# The SDK works alone. Adding the launcher later must give the default layout.
execute_process(
  COMMAND "${CMAKE_COMMAND}" -C "${work}/sdk/share/Shuttle/shuttle.cmake" -S "${repo}/example/use_provider/app" -B "${work}/sdk app" -DSHUTTLE_OFFLINE=ON
  COMMAND_ERROR_IS_FATAL ANY
)
check_install("${work}/sdk" "${sdk};${launchers}" --component CLI)
execute_process(COMMAND "${work}/sdk/${launcher}" plan -DSHUTTLE_OFFLINE=ON WORKING_DIRECTORY "${repo}/example/use_provider/app" COMMAND_ERROR_IS_FATAL ANY)

# Remove the original prefix before exercising the relocated installation.
execute_process(
  COMMAND "${CMAKE_COMMAND}" -E tar cf "${work}/shuttle.tar" share bin
  WORKING_DIRECTORY "${work}/prefix"
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${work}/prefix")
file(ARCHIVE_EXTRACT INPUT "${work}/shuttle.tar" DESTINATION "${work}/unpacked")
if(NOT EXISTS "${work}/unpacked/share/Shuttle/schemas/workspace-v1.schema.json")
  message(FATAL_ERROR "Missing workspace schema in installation")
endif()
set(modules "${work}/unpacked/share/Shuttle/cmake")
check_version("${work}/unpacked/${launcher}")
execute_process(
  COMMAND "${work}/unpacked/${launcher}" configure -B "${work}/nested app" -DSHUTTLE_OFFLINE=ON
  WORKING_DIRECTORY "${repo}/example/use_provider/app"
  COMMAND_ERROR_IS_FATAL ANY
)
if(powershell)
  set(
    powershell_cli
    "${powershell}"
    -NoProfile
    -NonInteractive
    -ExecutionPolicy
    Bypass
    -File
    "${work}/unpacked/bin/shuttle.ps1"
  )
  check_version(${powershell_cli})
  # PATH is set through the environment because a list element cannot hold
  # its semicolons. The working copy makes a wrong pick visible in the cache.
  set(path "$ENV{PATH}")
  cmake_path(GET CMAKE_COMMAND PARENT_PATH cmake_bin)
  set(alternate_cmake "${work}/alternate cmake")
  file(COPY "${CMAKE_COMMAND}" DESTINATION "${alternate_cmake}/bin")
  file(COPY "${CMAKE_ROOT}" DESTINATION "${alternate_cmake}/share")
  cmake_path(NATIVE_PATH cmake_bin cmake_bin)
  cmake_path(NATIVE_PATH alternate_cmake alternate_cmake)
  set(ENV{PATH} "${cmake_bin};${alternate_cmake}\\bin;${path}")
  execute_process(
    COMMAND ${powershell_cli} configure -B "${work}/powershell app" -G "${generator}" -DSHUTTLE_OFFLINE=ON
    WORKING_DIRECTORY "${repo}/example/use_provider/app"
    COMMAND_ERROR_IS_FATAL ANY
  )
  set(powershell_cache "${work}/powershell app/CMakeCache.txt")
  if(NOT EXISTS "${powershell_cache}")
    message(FATAL_ERROR "PowerShell launcher did not forward the build directory")
  endif()
  file(STRINGS "${powershell_cache}" selected_cmake REGEX "^CMAKE_COMMAND:INTERNAL=")
  if(NOT selected_cmake STREQUAL "CMAKE_COMMAND:INTERNAL=${CMAKE_COMMAND}")
    message(FATAL_ERROR "PowerShell launcher did not use the first CMake on PATH: ${selected_cmake}")
  endif()
  execute_process(COMMAND ${powershell_cli} invalid-command RESULT_VARIABLE result ERROR_VARIABLE error)
  if(NOT result STREQUAL "1" OR NOT error MATCHES "unknown command")
    message(FATAL_ERROR "PowerShell launcher returned ${result} for an invalid command\n${error}")
  endif()
  file(WRITE "${work}/broken cmake/cmake.exe" "")
  cmake_path(NATIVE_PATH work native_work)
  set(ENV{PATH} "${native_work}\\broken cmake;${path}")
  execute_process(COMMAND ${powershell_cli} plan RESULT_VARIABLE result ERROR_VARIABLE error)
  set(ENV{PATH} "${path}")
  if(result EQUAL 0)
    message(FATAL_ERROR "PowerShell launcher succeeded although CMake could not start\n${error}")
  endif()
endif()
set(
  configure
  "${CMAKE_COMMAND}"
  -G
  "${generator}"
  -DSHUTTLE_OFFLINE=ON
  "-DCMAKE_PREFIX_PATH=${work}/unpacked"
)
execute_process(
  COMMAND ${configure} -S "${CMAKE_CURRENT_LIST_DIR}" -B "${work}/explicit" "-Dexpected_modules=${modules}" "-Dexpected_version=${expected_version}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND
    ${configure} -S "${CMAKE_CURRENT_LIST_DIR}/../common/requests" -B "${work}/automatic" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${modules}/ShuttleProvider.cmake"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" "-Drepo=${repo}" "-Dmodules=${modules}" -P "${repo}/test/common/Bundle.cmake"
  WORKING_DIRECTORY "${work}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" "-Dmodules=${modules}" -P "${repo}/example/pure_cmake/Run.cmake"
  WORKING_DIRECTORY "${work}"
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${work}")
