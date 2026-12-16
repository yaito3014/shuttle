cmake_minimum_required(VERSION 3.24)
if(NOT SHUTTLE_BUNDLE OR NOT SHUTTLE_BUNDLE_SHA256 OR NOT SHUTTLE_DESTINATION OR EXISTS "${SHUTTLE_DESTINATION}")
  message(FATAL_ERROR "Specify a bundle, trusted SHA256 and a new destination")
endif()
file(SHA256 "${SHUTTLE_BUNDLE}" actual)
if(NOT actual STREQUAL SHUTTLE_BUNDLE_SHA256)
  message(FATAL_ERROR "Shuttle: bundle checksum mismatch")
endif()
string(RANDOM nonce)
set(stage "${SHUTTLE_DESTINATION}.${nonce}")
file(ARCHIVE_EXTRACT INPUT "${SHUTTLE_BUNDLE}" DESTINATION "${stage}")
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${stage}/workspace" "-DSHUTTLE_CACHE_DIR=${stage}/cache" -DSHUTTLE_OFFLINE=ON -DSHUTTLE_ACTION=VERIFY_CACHE -P
    "${stage}/provider/ShuttleTool.cmake"
  COMMAND_ERROR_IS_FATAL ANY
)
file(RENAME "${stage}" "${SHUTTLE_DESTINATION}")
