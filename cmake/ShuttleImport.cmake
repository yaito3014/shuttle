cmake_minimum_required(VERSION 3.24)
include("${CMAKE_CURRENT_LIST_DIR}/shuttle/Archive.cmake")
if(NOT SHUTTLE_BUNDLE OR NOT SHUTTLE_BUNDLE_SHA256 OR NOT SHUTTLE_DESTINATION OR EXISTS "${SHUTTLE_DESTINATION}" OR IS_SYMLINK "${SHUTTLE_DESTINATION}")
  message(FATAL_ERROR "Specify a bundle, trusted SHA256 and a new destination")
endif()
message(VERBOSE "Shuttle: verifying bundle ${SHUTTLE_BUNDLE}")
file(SHA256 "${SHUTTLE_BUNDLE}" actual)
if(NOT actual STREQUAL SHUTTLE_BUNDLE_SHA256)
  message(FATAL_ERROR "Shuttle: bundle checksum mismatch")
endif()
string(RANDOM nonce)
set(stage "${SHUTTLE_DESTINATION}.${nonce}")
_shuttle_check_archive("${SHUTTLE_BUNDLE}")
file(ARCHIVE_EXTRACT INPUT "${SHUTTLE_BUNDLE}" DESTINATION "${stage}")
_shuttle_check_links("${stage}")
foreach(directory IN ITEMS workspace cache provider)
  if(NOT IS_DIRECTORY "${stage}/${directory}" OR IS_SYMLINK "${stage}/${directory}")
    message(FATAL_ERROR "Shuttle: incomplete bundle layout")
  endif()
endforeach()
message(DEBUG "Shuttle: checking bundled workspace and cache offline")
execute_process(
  COMMAND
    "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${stage}/workspace" "-DSHUTTLE_CACHE_DIR=${stage}/cache" -DSHUTTLE_OFFLINE=ON -DSHUTTLE_ACTION=VERIFY_CACHE -P
    "${stage}/provider/ShuttleTool.cmake"
  COMMAND_ERROR_IS_FATAL ANY
)
file(RENAME "${stage}" "${SHUTTLE_DESTINATION}")
message(VERBOSE "Shuttle: imported bundle into ${SHUTTLE_DESTINATION}")
