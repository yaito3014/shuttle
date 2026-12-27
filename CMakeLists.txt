cmake_minimum_required(VERSION 3.24)

include(cmake/ShuttleVersion.cmake)
project(Shuttle VERSION "${SHUTTLE_VERSION}" DESCRIPTION "Extensible dependency resolution framework" LANGUAGES NONE)

if(PROJECT_IS_TOP_LEVEL)
  include(CTest)
  install(FILES LICENSE shuttle.cmake DESTINATION share/Shuttle COMPONENT SDK)
  install(DIRECTORY cmake DESTINATION share/Shuttle COMPONENT SDK FILES_MATCHING PATTERN "*.cmake" PATTERN "*.cmake.in")
  install(DIRECTORY schemas DESTINATION share/Shuttle COMPONENT SDK FILES_MATCHING PATTERN "*.schema.json")

  if(WIN32)
    install(PROGRAMS bin/shuttle.cmd bin/shuttle.ps1 DESTINATION bin COMPONENT CLI)
  else()
    install(PROGRAMS bin/shuttle DESTINATION bin COMPONENT CLI)
  endif()

  install(FILES docs/Installed.md DESTINATION share/Shuttle/docs COMPONENT Docs EXCLUDE_FROM_ALL)
endif()

option(SHUTTLE_BUILD_TESTING "Build Shuttle tests" ${PROJECT_IS_TOP_LEVEL})

if(BUILD_TESTING AND SHUTTLE_BUILD_TESTING)
  add_subdirectory(test)
endif()
