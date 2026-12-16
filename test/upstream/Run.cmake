cmake_minimum_required(VERSION 3.24)
set(root "${CMAKE_CURRENT_BINARY_DIR}/upstream")
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" -S "${CMAKE_CURRENT_LIST_DIR}" -B "${root}/build" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" -DSHUTTLE_OFFLINE=ON
    "-DCMAKE_INSTALL_PREFIX=${root}/install"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${root}/build" --target install
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" -S "${CMAKE_CURRENT_LIST_DIR}/app" -B "${root}/app" "-DCMAKE_PREFIX_PATH=${root}/install"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(COMMAND "${CMAKE_COMMAND}" --build "${root}/app" COMMAND_ERROR_IS_FATAL ANY)
execute_process(
  COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${root}/app" -C Debug --output-on-failure
  COMMAND_ERROR_IS_FATAL ANY
)
