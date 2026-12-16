cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(work "${CMAKE_CURRENT_BINARY_DIR}/linkage-${shared}-${nonce}")
file(COPY "${example}/" DESTINATION "${work}/producer")
file(COPY "${example}/app/" DESTINATION "${work}/independent")
set(prefix "${work}/prefix")
set(relocated "${work}/relocated")
if(shared)
  set(type SHARED_LIBRARY)
else()
  set(type STATIC_LIBRARY)
endif()

execute_process(
  COMMAND
    "${CMAKE_COMMAND}" -G "${generator}" -DCMAKE_BUILD_TYPE=Debug -S "${work}/producer" -B "${work}/build" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
    "-DBUILD_SHARED_LIBS=${shared}" "-Dexpected_type=${type}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${work}/build" --parallel 2
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --install "${work}/build" --config Debug --prefix "${prefix}"
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${work}/producer" "${work}/build")
file(RENAME "${prefix}" "${relocated}")
file(GLOB_RECURSE exports "${relocated}/*/viewerTargets.cmake")
file(READ "${exports}" contents)
if(NOT shared AND NOT contents MATCHES "LINK_ONLY:example::codec::core")
  message(FATAL_ERROR "Missing static link-only dependency")
endif()

execute_process(
  COMMAND
    "${CMAKE_COMMAND}" --fresh -G "${generator}" -DCMAKE_BUILD_TYPE=Debug -S "${work}/independent" -B "${work}/consumer" "-DCMAKE_PREFIX_PATH=${relocated}"
    "-Dexpected_type=${type}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(COMMAND "${CMAKE_COMMAND}" --build "${work}/consumer" COMMAND_ERROR_IS_FATAL ANY)
if(WIN32)
  set(ENV{PATH} "${relocated}/bin;$ENV{PATH}")
endif()
execute_process(
  COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${work}/consumer" -C Debug --output-on-failure
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${work}")
