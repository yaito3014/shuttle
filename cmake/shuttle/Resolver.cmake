include_guard(GLOBAL)

function(shuttle_register_source package source_dir target)
  string(SHA256 key "${package}")

  file(REAL_PATH "${source_dir}" source BASE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")

  if(NOT EXISTS "${source}/CMakeLists.txt")
    message(FATAL_ERROR "Shuttle: invalid source directory: ${source}")
  endif()

  get_property(registered GLOBAL PROPERTY "_SHUTTLE_${key}_SOURCE" SET)

  if(registered)
    message(FATAL_ERROR "Shuttle: duplicate registration of ${package}")
  endif()

  set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_SOURCE" "${source}")

  set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_TARGET" "${target}")
endfunction()

function(shuttle_try_resolve out_found package)
  set(${out_found} FALSE PARENT_SCOPE)

  string(SHA256 key "${package}")

  get_property(source GLOBAL PROPERTY "_SHUTTLE_${key}_SOURCE")

  # Unmanaged package: allow native resolution.
  if(NOT source)
    return()
  endif()

  cmake_parse_arguments(PARSE_ARGV 2 ARG "CONFIG;NO_MODULE;REQUIRED;QUIET" "" "")

  if(DEFINED ARG_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR "Shuttle: unsupported request for ${package}: " "${ARG_UNPARSED_ARGUMENTS}")
  endif()

  get_property(target GLOBAL PROPERTY "_SHUTTLE_${key}_TARGET")

  get_property(state GLOBAL PROPERTY "_SHUTTLE_${key}_STATE")

  if(state STREQUAL "RESOLVING")
    message(FATAL_ERROR "Shuttle: dependency cycle involving ${package}")

  elseif(NOT state STREQUAL "MATERIALIZED")
    if(TARGET "${target}")
      message(FATAL_ERROR "Shuttle: target already exists: ${target}")
    endif()

    set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_STATE" RESOLVING)

    add_subdirectory("${source}" "${CMAKE_BINARY_DIR}/_shuttle/${key}")

    if(NOT TARGET "${target}")
      message(FATAL_ERROR "Shuttle: ${package} did not provide ${target}")
    endif()

    set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_STATE" MATERIALIZED)
  endif()

  if(NOT TARGET "${target}")
    message(FATAL_ERROR "Shuttle: ${target} is not visible in this scope")
  endif()

  set(${out_found} TRUE PARENT_SCOPE)
endfunction()
