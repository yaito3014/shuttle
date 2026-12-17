cmake_minimum_required(VERSION 3.24)

project(Shuttle DESCRIPTION "Extensible dependency resolution framework" LANGUAGES NONE)

if(PROJECT_IS_TOP_LEVEL)
  include(CTest)
  install(DIRECTORY cmake/ DESTINATION share/Shuttle/cmake FILES_MATCHING PATTERN "*.cmake" PATTERN "*.cmake.in")
  install(FILES LICENSE README.md shuttle.cmake DESTINATION share/Shuttle)
  if(WIN32)
    install(PROGRAMS bin/shuttle.cmd DESTINATION bin)
  else()
    install(PROGRAMS bin/shuttle DESTINATION bin)
  endif()
  install(
    DIRECTORY schemas docs example benchmark
    DESTINATION share/Shuttle
    PATTERN "build" EXCLUDE
    PATTERN "CMakeFiles" EXCLUDE
    PATTERN "CMakeCache.txt" EXCLUDE
  )
  install(DIRECTORY test/contexts test/options DESTINATION share/Shuttle/test)
  install(FILES test/cache/Worker.cmake DESTINATION share/Shuttle/test/cache)
endif()

option(SHUTTLE_BUILD_TESTING "Build Shuttle tests" ${PROJECT_IS_TOP_LEVEL})

if(BUILD_TESTING AND SHUTTLE_BUILD_TESTING)
  add_subdirectory(test)
endif()
