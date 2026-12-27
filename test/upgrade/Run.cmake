cmake_minimum_required(VERSION 3.24)
include("${CMAKE_CURRENT_LIST_DIR}/../common/ValidateDocument.cmake")
validate_document(lock-v1 "${CMAKE_CURRENT_LIST_DIR}/workspace.lock.json" TRUE)

find_package(Git REQUIRED)
set(baseline 1258d341af7702de07c948e409d4c01b8b31b416)
execute_process(
  COMMAND "${GIT_EXECUTABLE}" -C "${repo}" cat-file -e "${baseline}^{commit}"
  ERROR_QUIET
  RESULT_VARIABLE missing
)
if(missing)
  message("Baseline commit unavailable in this distribution")
  return()
endif()
string(RANDOM nonce)
set(work "${CMAKE_CURRENT_BINARY_DIR}/upgrade-${nonce}")
file(MAKE_DIRECTORY "${work}")
execute_process(
  COMMAND "${GIT_EXECUTABLE}" -C "${repo}" archive "--output=${work}/previous.tar" "${baseline}" cmake example/use_provider
  COMMAND_ERROR_IS_FATAL ANY
)
file(ARCHIVE_EXTRACT INPUT "${work}/previous.tar" DESTINATION "${work}")
set(src "${work}/example/use_provider")
set(
  configure
  "${CMAKE_COMMAND}"
  -S
  "${src}"
  -B
  "${work}/build"
)
execute_process(COMMAND ${configure} "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${work}/cmake/ShuttleProvider.cmake" COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND "${CMAKE_COMMAND}" --build "${work}/build" COMMAND_ERROR_IS_FATAL ANY)
file(REMOVE_RECURSE "${work}/cmake")
set(lock "${work}/workspace.lock.json")
configure_file("${CMAKE_CURRENT_LIST_DIR}/workspace.lock.json" "${lock}" COPYONLY)
file(SHA256 "${lock}" before)
execute_process(
  COMMAND ${configure} "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}" "-DSHUTTLE_SOURCE_LOCK=${lock}" -DSHUTTLE_OFFLINE=ON
  COMMAND_ERROR_IS_FATAL ANY
)
execute_process(COMMAND "${CMAKE_COMMAND}" --build "${work}/build" COMMAND_ERROR_IS_FATAL ANY)
file(SHA256 "${lock}" after)
if(NOT before STREQUAL after)
  message(FATAL_ERROR "Upgrade modified existing lock")
endif()
file(REMOVE_RECURSE "${work}")
