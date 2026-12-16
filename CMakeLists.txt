cmake_minimum_required(VERSION 3.24)

project(Shuttle DESCRIPTION "Extensible dependency resolution framework")

if(PROJECT_IS_TOP_LEVEL)
  include(CTest)
endif()

option(SHUTTLE_BUILD_TESTING "Build Shuttle tests" ${PROJECT_IS_TOP_LEVEL})

if(BUILD_TESTING AND SHUTTLE_BUILD_TESTING)
  add_subdirectory(test)
endif()
