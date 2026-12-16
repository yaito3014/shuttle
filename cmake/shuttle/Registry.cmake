include_guard(GLOBAL)

# Public package names (and aliases) point to an identity. Never derive
# the identity from a target, directory, or acquisition method.
function(_shuttle_lookup out name)
  get_property(key GLOBAL PROPERTY "_SHUTTLE_NAME_${name}")
  set(${out} "${key}" PARENT_SCOPE)
endfunction()

function(_shuttle_register name)
  cmake_parse_arguments(
    PARSE_ARGV 1
    pkg
    "PREFER_INSTALLED"
    "ADAPTER;ID;SOURCE;TARGET;VERSION;COMPATIBILITY;GIT_REPOSITORY;GIT_REVISION;URL;SHA256;HEADER;SOURCE_SUBDIR"
    "ALIASES;COMPONENTS;PATCHES;OPTIONS"
  )
  if(DEFINED pkg_UNPARSED_ARGUMENTS OR DEFINED pkg_KEYWORDS_MISSING_VALUES)
    message(FATAL_ERROR "Shuttle: invalid registration for ${name}: ${pkg_UNPARSED_ARGUMENTS} ${pkg_KEYWORDS_MISSING_VALUES}")
  endif()
  if(DEFINED pkg_VERSION AND NOT pkg_VERSION MATCHES "^[0-9]+([.][0-9]+)?([.][0-9]+)?([.][0-9]+)?$")
    message(FATAL_ERROR "Shuttle: invalid package version ${pkg_VERSION}")
  endif()
  if(NOT DEFINED pkg_COMPATIBILITY)
    set(pkg_COMPATIBILITY AnyNewerVersion)
  endif()
  if(NOT DEFINED pkg_ID)
    set(pkg_ID "${name}")
  endif()
  if(pkg_ID STREQUAL "" OR NOT pkg_TARGET)
    message(FATAL_ERROR "Shuttle: ${name} requires a nonempty identity and target")
  endif()

  if(NOT DEFINED pkg_SOURCE)
    _shuttle_validate_pin()
  elseif(DEFINED pkg_GIT_REPOSITORY OR DEFINED pkg_URL OR DEFINED pkg_GIT_REVISION OR DEFINED pkg_SHA256 OR DEFINED pkg_HEADER OR DEFINED pkg_PATCHES)
    message(FATAL_ERROR "Shuttle: local source ${name} cannot specify acquisition inputs")
  endif()
  if(DEFINED SHUTTLE_SOURCE_DIR_${name})
    set(pkg_SOURCE "${SHUTTLE_SOURCE_DIR_${name}}")
    set(pkg_PREFER_INSTALLED FALSE)
    set(pkg_SOURCE_ORIGIN OVERRIDE)
  elseif(DEFINED pkg_SOURCE)
    set(pkg_SOURCE_ORIGIN WORKSPACE)
  else()
    set(pkg_SOURCE_ORIGIN PINNED)
  endif()
  if(pkg_PREFER_INSTALLED AND (pkg_ALIASES OR pkg_OPTIONS))
    message(FATAL_ERROR "Shuttle: installed probes require a canonical name and no source option constraints")
  endif()
  if(DEFINED pkg_SOURCE)
    file(REAL_PATH "${pkg_SOURCE}" pkg_SOURCE BASE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
    if(NOT IS_DIRECTORY "${pkg_SOURCE}" OR (NOT pkg_HEADER AND NOT pkg_ADAPTER AND NOT EXISTS "${pkg_SOURCE}/${pkg_SOURCE_SUBDIR}/CMakeLists.txt"))
      message(FATAL_ERROR "Shuttle: invalid source directory: ${pkg_SOURCE}")
    endif()
  endif()
  foreach(mapping IN LISTS pkg_COMPONENTS)
    if(NOT mapping MATCHES "^[^=]+=[^=]+$")
      message(FATAL_ERROR "Shuttle: invalid component mapping ${mapping} for ${name}")
    endif()
  endforeach()
  set(patches)
  foreach(patch IN LISTS pkg_PATCHES)
    file(REAL_PATH "${patch}" patch BASE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
    list(APPEND patches "${patch}")
  endforeach()
  set(pkg_PATCHES "${patches}")

  string(SHA256 key "${pkg_ID}")
  get_property(previous GLOBAL PROPERTY "_SHUTTLE_${key}_NAME")
  if(previous)
    message(FATAL_ERROR "Shuttle: duplicate registration of ${name} (identity ${pkg_ID} belongs to ${previous})")
  endif()
  foreach(alias IN ITEMS "${name}" ${pkg_ALIASES})
    if(NOT alias MATCHES "^[a-zA-Z0-9_][a-zA-Z0-9_.+-]*$")
      message(FATAL_ERROR "Shuttle: invalid package name '${alias}'")
    endif()
    _shuttle_lookup(existing "${alias}")
    if(existing)
      message(FATAL_ERROR "Shuttle: duplicate registration of ${alias}")
    endif()
    set_property(GLOBAL PROPERTY "_SHUTTLE_NAME_${alias}" "${key}")
  endforeach()

  set_property(GLOBAL APPEND PROPERTY _SHUTTLE_KEYS "${key}")
  set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_NAME" "${name}")
  foreach(
    field
    IN
    ITEMS
      ALIASES
      ADAPTER
      PREFER_INSTALLED
      ID
      SOURCE
      SOURCE_ORIGIN
      TARGET
      VERSION
      COMPATIBILITY
      COMPONENTS
      GIT_REPOSITORY
      GIT_REVISION
      URL
      SHA256
      HEADER
      SOURCE_SUBDIR
      PATCHES
  )
    set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_${field}" "${pkg_${field}}")
  endforeach()
  shuttle_require_options("${name}" ${pkg_OPTIONS})
  if(SHUTTLE_GRAPH_LOCK)
    _shuttle_check_locked_input("${key}" "${pkg_ID}")
  endif()
endfunction()

function(shuttle_require_options name)
  if(NOT DEFINED _shuttle_requester)
    set(_shuttle_requester "${CMAKE_CURRENT_SOURCE_DIR}")
  endif()
  _shuttle_lookup(key "${name}")
  if(NOT key)
    message(FATAL_ERROR "Shuttle: unknown package ${name}")
  endif()
  get_property(state GLOBAL PROPERTY "_SHUTTLE_${key}_STATE")
  get_property(native GLOBAL PROPERTY "_SHUTTLE_${key}_PREFER_INSTALLED")
  foreach(spec IN LISTS ARGN)
    if(native OR NOT spec MATCHES "^([a-zA-Z_][a-zA-Z_0-9]*)=(.*)$")
      message(FATAL_ERROR "Shuttle: expected a source option NAME=value for ${name}, got ${spec}")
    endif()
    set(option_name "${CMAKE_MATCH_1}")
    set(value "${CMAKE_MATCH_2}")
    set(property "_SHUTTLE_${key}_OPTION_${option_name}")
    get_property(known GLOBAL PROPERTY "${property}" SET)
    get_property(previous GLOBAL PROPERTY "${property}")
    if(known AND NOT value STREQUAL previous)
      get_property(origin GLOBAL PROPERTY "${property}_ORIGIN")
      _shuttle_record("${name}" CONFLICT "${spec} differs from ${origin}")
      message(FATAL_ERROR "Shuttle: conflicting option ${spec} for ${name} from ${_shuttle_requester}, previously ${previous} from ${origin}")
    elseif(NOT known)
      if(state)
        message(FATAL_ERROR "Shuttle: cannot add ${spec} after selecting ${name}")
      endif()
      set_property(GLOBAL PROPERTY "${property}" "${value}")
      set_property(GLOBAL PROPERTY "${property}_ORIGIN" "${_shuttle_requester}")
      set_property(GLOBAL APPEND PROPERTY "_SHUTTLE_${key}_OPTIONS" "${option_name}")
    endif()
  endforeach()
endfunction()

function(shuttle_register_source package source_dir target)
  _shuttle_register("${package}" SOURCE "${source_dir}" TARGET "${target}" ${ARGN})
endfunction()

function(shuttle_register_dependency name)
  _shuttle_register("${name}" ${ARGN})
endfunction()
