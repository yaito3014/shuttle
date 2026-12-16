include_guard(GLOBAL)

# SOURCE_ID covers all local inputs and build recipes. VARIANT identifies
# ABI dimensions beyond those visible to CMake (including native libraries).
function(shuttle_binary_key out)
  cmake_parse_arguments(PARSE_ARGV 1 arg "" "NAME;SOURCE_ID;CONFIG;VARIANT" "")
  if(DEFINED arg_UNPARSED_ARGUMENTS OR DEFINED arg_KEYWORDS_MISSING_VALUES)
    message(FATAL_ERROR "Shuttle: invalid binary key arguments")
  endif()
  shuttle_plan(graph)
  shuttle_source_lock(inputs)
  _shuttle_context(context)
  set(identity [[{"format":1}]])
  foreach(field IN ITEMS NAME SOURCE_ID CONFIG VARIANT)
    if("${arg_${field}}" STREQUAL "")
      message(FATAL_ERROR "Shuttle: missing binary key ${field}")
    endif()
    _shuttle_quote(value "${arg_${field}}")
    string(JSON identity SET "${identity}" "${field}" "${value}")
  endforeach()
  string(TOUPPER "${arg_CONFIG}" config)
  foreach(
    field
    IN
    ITEMS
      CMAKE_SIZEOF_VOID_P
      CMAKE_C_COMPILER_TARGET
      CMAKE_MSVC_RUNTIME_LIBRARY
      CMAKE_OSX_ARCHITECTURES
      CMAKE_OSX_DEPLOYMENT_TARGET
      CMAKE_POSITION_INDEPENDENT_CODE
      CMAKE_C_STANDARD
      CMAKE_CXX_STANDARD
      CMAKE_C_FLAGS
      CMAKE_CXX_FLAGS
      CMAKE_C_FLAGS_${config}
      CMAKE_CXX_FLAGS_${config}
  )
    _shuttle_quote(value "${${field}}")
    string(JSON context SET "${context}" "${field}" "${value}")
  endforeach()
  foreach(part IN ITEMS context graph inputs)
    string(JSON identity SET "${identity}" "${part}" "${${part}}")
  endforeach()
  string(SHA256 key "${identity}")
  set(${out} "${key}" PARENT_SCOPE)
endfunction()
