cmake_minimum_required(VERSION 3.24)
project(Cache LANGUAGES NONE)
if(bad_pin)
  shuttle_register_dependency(
    Bad
    TARGET
    bad
    GIT_REPOSITORY
    invalid
    GIT_REVISION
    main
  )
elseif(bad_url)
  string(REPEAT "0" 64 zeros)
  shuttle_register_dependency(
    Bad
    TARGET
    bad
    URL
    "${bad_url}"
    HEADER
    header.h
    SHA256
    "${zeros}"
  )
  find_package(Bad REQUIRED)
endif()
find_package(Archive REQUIRED)
find_package(FromGit REQUIRED)
find_package(Single REQUIRED)
get_target_property(dir Single::Single INTERFACE_INCLUDE_DIRECTORIES)
if(NOT EXISTS "${dir}/nested/single.h")
  message(FATAL_ERROR "Missing single header")
endif()
