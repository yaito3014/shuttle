include("${CMAKE_CURRENT_LIST_DIR}/Shuttle.cmake")

macro(shuttle_provide_dependency method package_name)
  if("${method}" STREQUAL "FIND_PACKAGE")
    set(${package_name}_FOUND FALSE)
    _shuttle_prepare_request("${package_name}" PROVIDER ${ARGN})
    if(_shuttle_probe_args)
      # Run in caller scope to preserve the native package's result variables.
      find_package("${package_name}" ${_shuttle_probe_args} BYPASS_PROVIDER)
      _shuttle_finish_probe("${package_name}")
    endif()
    unset(_shuttle_probe_args)
  endif()
endmacro()

cmake_language(SET_DEPENDENCY_PROVIDER shuttle_provide_dependency SUPPORTED_METHODS FIND_PACKAGE)
