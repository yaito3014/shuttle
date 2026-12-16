include_guard(GLOBAL)

function(_shuttle_context out)
  set(context "{}")
  foreach(
    field
    IN
    ITEMS
      CMAKE_SYSTEM_NAME
      CMAKE_SYSTEM_PROCESSOR
      CMAKE_C_COMPILER_ID
      CMAKE_C_COMPILER_VERSION
      CMAKE_CXX_COMPILER_ID
      CMAKE_CXX_COMPILER_VERSION
      CMAKE_CXX_COMPILER_TARGET
      CMAKE_SYSROOT
      CMAKE_BUILD_TYPE
      CMAKE_CONFIGURATION_TYPES
      BUILD_SHARED_LIBS
      SHUTTLE_CONTEXT_ID
  )
    _shuttle_quote(value "${${field}}")
    string(JSON context SET "${context}" "${field}" "${value}")
  endforeach()
  if(CMAKE_TOOLCHAIN_FILE)
    file(SHA256 "${CMAKE_TOOLCHAIN_FILE}" hash)
    _shuttle_quote(value "${hash}")
    string(JSON context SET "${context}" toolchain "${value}")
  endif()
  set(${out} "${context}" PARENT_SCOPE)
endfunction()

function(shuttle_resolution_lock out)
  shuttle_plan(graph)
  shuttle_source_lock(inputs)
  _shuttle_context(context)
  string(JSON graph SET "${graph}" inputs "${inputs}")
  string(JSON graph SET "${graph}" context "${context}")
  get_property(keys GLOBAL PROPERTY _SHUTTLE_KEYS)
  foreach(key IN LISTS keys)
    get_property(id GLOBAL PROPERTY "_SHUTTLE_${key}_ID")
    get_property(origin GLOBAL PROPERTY "_SHUTTLE_${key}_ORIGIN")
    get_property(config GLOBAL PROPERTY "_SHUTTLE_${key}_INSTALLED")
    if(config)
      if(NOT SHUTTLE_LOCK_INSTALLED STREQUAL "VERIFY")
        message(FATAL_ERROR "Shuttle: installed selection ${id} excluded from resolution lock")
      endif()
      cmake_path(GET config PARENT_PATH directory)
      _shuttle_tree_hash(hash "${directory}")
      get_property(version GLOBAL PROPERTY "_SHUTTLE_${key}_INSTALLED_VERSION")
      foreach(field IN ITEMS config hash version)
        _shuttle_quote(value "${${field}}")
        string(JSON graph SET "${graph}" packages "${id}" "${field}" "${value}")
      endforeach()
    elseif(origin STREQUAL "OVERRIDE")
      message(FATAL_ERROR "Shuttle: resolution locks require canonical source for ${id}")
    elseif(NOT origin)
      set(origin UNUSED)
    endif()
    _shuttle_quote(value "${origin}")
    string(JSON graph SET "${graph}" packages "${id}" origin "${value}")
  endforeach()
  set(${out} "${graph}" PARENT_SCOPE)
endfunction()

function(_shuttle_graph_finalize)
  shuttle_resolution_lock(graph)
  _shuttle_write_lock("${SHUTTLE_GRAPH_LOCK}" "${SHUTTLE_GRAPH_ACTION}" "${graph}")
endfunction()
