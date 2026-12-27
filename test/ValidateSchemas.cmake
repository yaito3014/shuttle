cmake_minimum_required(VERSION 3.24)
file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}/.." repo)
set(provider "${repo}/cmake/ShuttleProvider.cmake")

foreach(
  suite
  IN
  ITEMS schema conditions plugins git_refs upgrade
)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" "-Drepo=${repo}" "-Dprovider=${provider}" "-Dvalidator=${validator}" -P "${CMAKE_CURRENT_LIST_DIR}/${suite}/Run.cmake"
    COMMAND_ERROR_IS_FATAL ANY
  )
endforeach()
