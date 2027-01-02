include_guard(GLOBAL)

function(_shuttle_no_cmakelists out name)
  set(${out} "${name} has no CMakeLists.txt. Define its targets in an adapter, or set source_subdir if the file is in a subdirectory." PARENT_SCOPE)
endfunction()

function(_shuttle_record name status reason)
  _shuttle_event("${name}" "${status}" "${reason}")
  set_property(GLOBAL PROPERTY "_SHUTTLE_RESULT_${name}" "${status}")
  set_property(GLOBAL PROPERTY "_SHUTTLE_REASON_${name}" "${reason}")
endfunction()

function(shuttle_get_result name status reason)
  get_property(result GLOBAL PROPERTY "_SHUTTLE_RESULT_${name}")
  get_property(detail GLOBAL PROPERTY "_SHUTTLE_REASON_${name}")
  set(${status} "${result}" PARENT_SCOPE)
  set(${reason} "${detail}" PARENT_SCOPE)
endfunction()

function(_shuttle_finish_request name)
  if(${name}_FOUND)
    _shuttle_record("${name}" RESOLVED "requirements satisfied")
  else()
    _shuttle_record("${name}" UNAVAILABLE "${${name}_NOT_FOUND_MESSAGE}")
  endif()
endfunction()

function(_shuttle_select key origin)
  get_property(name GLOBAL PROPERTY "_SHUTTLE_${key}_NAME")
  message(VERBOSE "Shuttle: using ${origin} for ${name}")
  get_property(chain GLOBAL PROPERTY _SHUTTLE_CHAIN)
  set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_FIRST" "${CMAKE_CURRENT_SOURCE_DIR}")
  set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_CHAIN" "${chain}")
  set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_ORIGIN" "${origin}")
endfunction()

function(shuttle_get_selection name prefix)
  _shuttle_lookup(key "${name}")
  foreach(
    field
    IN
    ITEMS NAME ID ORIGIN FIRST CHAIN STATE TARGET OPTIONS
  )
    get_property(value GLOBAL PROPERTY "_SHUTTLE_${key}_${field}")
    if(field STREQUAL "OPTIONS")
      set(pairs "")
      foreach(option IN LISTS value)
        get_property(setting GLOBAL PROPERTY "_SHUTTLE_${key}_OPTION_${option}")
        list(APPEND pairs "${option}=${setting}")
      endforeach()
      set(value "${pairs}")
    endif()
    set(${prefix}_${field} "${value}" PARENT_SCOPE)
  endforeach()
endfunction()

function(_shuttle_event name decision reason)
  # Only report internal reasons. Native package diagnostics and caller
  # arguments can contain credentials or option values.
  if(name MATCHES "^[A-Za-z0-9_.+-]+$")
    # A v2 candidate is identified internally by release@array-index.
    string(REGEX REPLACE "^release (unversioned|[0-9.]+)@([0-9]+)" "candidate[\\2], version \\1" detail "${reason}")
    if(decision MATCHES "^(UNAVAILABLE|UNSUPPORTED)$" OR detail MATCHES "://|=|@|[\r\n]")
      message(DEBUG "Shuttle: ${name} ${decision}")
    else()
      message(DEBUG "Shuttle: ${name} ${decision} (${detail})")
    endif()
  endif()
  if(NOT SHUTTLE_TRACE_FILE)
    return()
  endif()
  shuttle_get_selection("${name}" selection)
  get_property(chain GLOBAL PROPERTY _SHUTTLE_CHAIN)
  set(requester "${CMAKE_CURRENT_SOURCE_DIR}")
  set(canonical "${selection_NAME}")
  set(origin "${selection_ORIGIN}")
  set(first "${selection_FIRST}")
  set(event "{}")
  # Keep URLs, raw arguments and option values out of log files.
  foreach(
    field
    IN
    ITEMS name canonical requester chain first origin decision reason
  )
    set(value "${${field}}")
    if(value MATCHES "://|=|@")
      set(value "[redacted]")
    endif()
    _shuttle_quote(quoted "${value}")
    string(JSON event SET "${event}" "${field}" "${quoted}")
  endforeach()
  string(REPLACE "\n" "" event "${event}")
  file(APPEND "${SHUTTLE_TRACE_FILE}" "${event}\n")
endfunction()

function(shuttle_explain name out)
  shuttle_get_selection("${name}" selected)
  shuttle_get_result("${name}" status detail)
  set(${out} "${name} (${selected_NAME}) ${status}: ${detail}. Origin ${selected_ORIGIN}, selected by ${selected_FIRST} via [${selected_CHAIN}]" PARENT_SCOPE)
endfunction()
