set(reject_in_version_file TRUE)

find_package(RedirectFixture 2.0 EXACT CONFIG QUIET)
if(NOT "${CMAKE_FIND_PACKAGE_REDIRECTS_DIR}/RedirectFixtureConfig.cmake" IN_LIST RedirectFixture_CONSIDERED_CONFIGS)
  message(FATAL_ERROR "Expected CMake to consider the redirect before loading the installed config")
endif()
if(NOT redirect_provider_called OR NOT RedirectFixture_FOUND OR NOT redirect_origin STREQUAL "installed")
  message(FATAL_ERROR "Expected native discovery to continue after the redirect version file rejected the request")
endif()
