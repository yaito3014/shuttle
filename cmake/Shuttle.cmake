include_guard(GLOBAL)

if(CMAKE_VERSION VERSION_LESS "3.24")
  message(FATAL_ERROR "Shuttle requires CMake 3.24 or later")
endif()

include("${CMAKE_CURRENT_LIST_DIR}/shuttle/Resolver.cmake")
