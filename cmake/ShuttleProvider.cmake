include("${CMAKE_CURRENT_LIST_DIR}/Shuttle.cmake")

macro(shuttle_provide_dependency method package_name)
  if("${method}" STREQUAL "FIND_PACKAGE")
    shuttle_try_resolve("${package_name}_FOUND" "${package_name}" ${ARGN})
  endif()
endmacro()

cmake_language(SET_DEPENDENCY_PROVIDER shuttle_provide_dependency SUPPORTED_METHODS FIND_PACKAGE)
