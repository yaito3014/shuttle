cmake_minimum_required(VERSION 3.24)
project(ShuttleUnmanagedFixture LANGUAGES NONE)

find_package(NativeFixture CONFIG REQUIRED PATHS "${CMAKE_CURRENT_SOURCE_DIR}/prefix" NO_DEFAULT_PATH)

if(NOT NativeFixture_FOUND OR NOT TARGET fixture::native)
  message(FATAL_ERROR "Expected CMake to load the unmanaged package config")
endif()
