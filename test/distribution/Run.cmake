cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(work "${CMAKE_CURRENT_BINARY_DIR}/distribution-${nonce}")
execute_process(
  COMMAND "${CMAKE_COMMAND}" --install "${build}" --prefix "${work}/prefix"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" -E tar cf "${work}/shuttle.tar" share bin
  WORKING_DIRECTORY "${work}/prefix"
  COMMAND_ERROR_IS_FATAL ANY
)
file(ARCHIVE_EXTRACT INPUT "${work}/shuttle.tar" DESTINATION "${work}/unpacked")
if(NOT EXISTS "${work}/unpacked/share/Shuttle/schemas/workspace-v1.schema.json")
  message(FATAL_ERROR "Missing workspace schema in installation")
endif()
set(launcher "${work}/unpacked/bin/shuttle")
if(WIN32)
  string(APPEND launcher ".cmd")
endif()
execute_process(
  COMMAND "${launcher}" configure -B "${work}/nested app" -DSHUTTLE_OFFLINE=ON
  WORKING_DIRECTORY "${work}/unpacked/share/Shuttle/example/use_provider/app"
  COMMAND_ERROR_IS_FATAL ANY
)
set(
  configure
  "${CMAKE_COMMAND}"
  -G
  "${generator}"
  -DSHUTTLE_OFFLINE=ON
  "-DCMAKE_PREFIX_PATH=${work}/unpacked"
)
execute_process(
  COMMAND ${configure} -S "${CMAKE_CURRENT_LIST_DIR}" -B "${work}/explicit"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND
    ${configure} -S "${CMAKE_CURRENT_LIST_DIR}/../requests" -B "${work}/automatic"
    "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${work}/unpacked/share/Shuttle/cmake/ShuttleProvider.cmake"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" "-Drepo=${CMAKE_CURRENT_LIST_DIR}/../.." "-Dmodules=${work}/unpacked/share/Shuttle/cmake" -P
    "${CMAKE_CURRENT_LIST_DIR}/../bundle/Run.cmake"
  WORKING_DIRECTORY "${work}"
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
  COMMAND "${CMAKE_COMMAND}" -P "${work}/unpacked/share/Shuttle/example/pure_cmake/Run.cmake"
  WORKING_DIRECTORY "${work}"
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${work}")
