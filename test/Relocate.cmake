cmake_minimum_required(VERSION 3.24)
set(work "${CMAKE_CURRENT_BINARY_DIR}/linkage-${shared}")
set(prefix "${work}/prefix")
set(relocated "${work}/relocated")
if(shared)
  set(type SHARED_LIBRARY)
else()
  set(type STATIC_LIBRARY)
endif()

execute_process(
  COMMAND
    "${CMAKE_COMMAND}" -G "${generator}" -S "${example}" -B "${work}/build" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" "-DBUILD_SHARED_LIBS=${shared}"
    "-Dexpected_type=${type}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${work}/build" --parallel 2
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --install "${work}/build" --prefix "${prefix}"
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${relocated}")
file(RENAME "${prefix}" "${relocated}")
file(GLOB_RECURSE exports "${relocated}/*/viewerTargets.cmake")
file(READ "${exports}" contents)
if(NOT shared AND NOT contents MATCHES "LINK_ONLY:example::codec::core")
  message(FATAL_ERROR "Missing static link-only dependency")
endif()

execute_process(
  COMMAND "${CMAKE_COMMAND}" --fresh -G "${generator}" -S "${example}/app" -B "${work}/consumer" "-DCMAKE_PREFIX_PATH=${relocated}" "-Dexpected_type=${type}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(COMMAND "${CMAKE_COMMAND}" --build "${work}/consumer" COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${work}/consumer" --output-on-failure COMMAND_ERROR_IS_FATAL ANY)
