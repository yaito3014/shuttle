cmake_minimum_required(VERSION 3.24)

set(fixture_arguments "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}")
if(fetchcontent)
  list(APPEND fixture_arguments -DSHUTTLE_FETCHCONTENT=ON)
endif()
if(DEFINED fixture_case)
  list(APPEND fixture_arguments "-Dfixture_case=${fixture_case}")
endif()

execute_process(
  COMMAND "${CMAKE_COMMAND}" --fresh -S "${source_dir}" -B "${binary_dir}" ${fixture_arguments}
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE output
)

if(DEFINED expected_error)
  string(FIND "${output}" "${expected_error}" diagnostic)
  if(result STREQUAL "0" OR diagnostic EQUAL -1)
    message(FATAL_ERROR "Expected configure to fail with '${expected_error}', got exit status ${result}:\n${output}")
  endif()
elseif(NOT result STREQUAL "0")
  message(FATAL_ERROR "Configure failed with exit status ${result}:\n${output}")
endif()

if(repeat_configure)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -S "${source_dir}" -B "${binary_dir}" "-DShuttleNative_DIR=${binary_dir}/stale"
    COMMAND_ERROR_IS_FATAL ANY
  )
endif()
