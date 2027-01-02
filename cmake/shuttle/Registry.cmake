include_guard(GLOBAL)

# Public package names (and aliases) point to an identity. Never derive
# the identity from a target, directory, or acquisition method.
function(_shuttle_lookup out name)
  get_property(key GLOBAL PROPERTY "_SHUTTLE_NAME_${name}")
  set(${out} "${key}" PARENT_SCOPE)
endfunction()

function(_shuttle_check_policy policy)
  if(NOT policy MATCHES "^(AnyNewerVersion|SameMajorVersion|SameMinorVersion|ExactVersion)$")
    message(FATAL_ERROR "Shuttle: invalid compatibility policy ${policy}")
  endif()
endfunction()

function(_shuttle_register name)
  cmake_parse_arguments(
    PARSE_ARGV 1
    pkg
    "PREFER_INSTALLED"
    "ADAPTER;ID;SOURCE;TARGET;VERSION;COMPATIBILITY;GIT_REPOSITORY;GIT_REVISION;GIT_TAG;GIT_BRANCH;URL;SHA256;HEADER;SOURCE_SUBDIR"
    "ALIASES;COMPONENTS;PATCHES;TRANSFORMS;OPTIONS"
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
  _shuttle_check_policy("${pkg_COMPATIBILITY}")
  if(NOT DEFINED pkg_ID)
    set(pkg_ID "${name}")
  endif()
  if(pkg_ID STREQUAL "" OR NOT pkg_TARGET)
    message(FATAL_ERROR "Shuttle: ${name} requires a nonempty identity and target")
  endif()

  string(SHA256 key "${pkg_ID}")
  get_property(external GLOBAL PROPERTY "_SHUTTLE_EXTERNAL_${key}" SET)
  if(external)
    message(FATAL_ERROR "Shuttle: conflicting ownership of ${pkg_ID} with an external backend")
  endif()
  get_property(backend GLOBAL PROPERTY "_SHUTTLE_${key}_BACKEND" SET)
  set(pkg_GIT_REF "")
  if(NOT backend AND NOT DEFINED pkg_SOURCE)
    _shuttle_validate_pin()
  elseif(
    DEFINED pkg_GIT_REPOSITORY
    OR DEFINED pkg_URL
    OR DEFINED pkg_GIT_REVISION
    OR DEFINED pkg_GIT_TAG
    OR DEFINED pkg_GIT_BRANCH
    OR DEFINED pkg_SHA256
    OR DEFINED pkg_HEADER
    OR DEFINED pkg_PATCHES
    OR DEFINED pkg_TRANSFORMS
  )
    message(FATAL_ERROR "Shuttle: local source ${name} cannot specify acquisition inputs")
  endif()
  # Source locks describe the declaration even when a developer opts into
  # a prepared source override. Resolution locks still reject overrides.
  set(pkg_CANONICAL_SOURCE "")
  if(DEFINED pkg_SOURCE)
    file(REAL_PATH "${pkg_SOURCE}" pkg_CANONICAL_SOURCE BASE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
  endif()
  if(backend)
    set(pkg_SOURCE_ORIGIN BACKEND)
  elseif(DEFINED SHUTTLE_SOURCE_DIR_${name})
    if(SHUTTLE_GRAPH_LOCK)
      message(FATAL_ERROR "Shuttle: resolution locks require canonical source for ${pkg_ID}")
    endif()
    set(pkg_SOURCE "${SHUTTLE_SOURCE_DIR_${name}}")
    set(pkg_PREFER_INSTALLED FALSE)
    set(pkg_SOURCE_ORIGIN OVERRIDE)
  elseif(DEFINED pkg_SOURCE)
    set(pkg_SOURCE_ORIGIN WORKSPACE)
  else()
    set(pkg_SOURCE_ORIGIN PINNED)
  endif()
  get_property(probe GLOBAL PROPERTY "_SHUTTLE_COLLECTION_${key}_installed")
  if(pkg_PREFER_INSTALLED AND (pkg_ALIASES OR (pkg_OPTIONS AND NOT probe)))
    message(FATAL_ERROR "Shuttle: installed probes require a canonical name and no source option constraints")
  endif()
  if(DEFINED pkg_SOURCE)
    file(REAL_PATH "${pkg_SOURCE}" pkg_SOURCE BASE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
    if(NOT IS_DIRECTORY "${pkg_SOURCE}")
      message(FATAL_ERROR "Shuttle: invalid source directory: ${pkg_SOURCE}")
    endif()
    cmake_path(APPEND pkg_SOURCE "${pkg_SOURCE_SUBDIR}" OUTPUT_VARIABLE entry)
    if(NOT pkg_HEADER AND NOT pkg_ADAPTER AND NOT EXISTS "${entry}/CMakeLists.txt")
      _shuttle_no_cmakelists(problem "${name}")
      message(FATAL_ERROR "Shuttle: ${problem}\nSource: ${entry}")
    endif()
  endif()
  foreach(mapping IN LISTS pkg_COMPONENTS)
    if(NOT mapping MATCHES "^[^=]+=[^=]+$")
      message(FATAL_ERROR "Shuttle: invalid component mapping ${mapping} for ${name}")
    endif()
  endforeach()
  foreach(field IN ITEMS PATCHES TRANSFORMS)
    set(paths "")
    foreach(input IN LISTS pkg_${field})
      cmake_path(ABSOLUTE_PATH input BASE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}" NORMALIZE)
      list(APPEND paths "${input}")
    endforeach()
    set(pkg_${field} "${paths}")
  endforeach()

  get_property(previous GLOBAL PROPERTY "_SHUTTLE_${key}_NAME")
  if(previous AND _shuttle_binding STREQUAL key)
    # Replace the recipe, retaining options required independently of it.
    get_property(required GLOBAL PROPERTY "_SHUTTLE_${key}_CONSTRAINED_OPTIONS")
    set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_OPTIONS" "${required}")
    set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_PREFER_INSTALLED" FALSE)
  elseif(previous)
    message(FATAL_ERROR "Shuttle: duplicate registration of ${name} (identity ${pkg_ID} belongs to ${previous})")
  else()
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
  endif()
  set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_NAME" "${name}")
  foreach(
    field
    IN
    ITEMS
      ALIASES
      ADAPTER
      ID
      SOURCE
      SOURCE_ORIGIN
      CANONICAL_SOURCE
      TARGET
      VERSION
      COMPATIBILITY
      COMPONENTS
      GIT_REPOSITORY
      GIT_REVISION
      GIT_REF
      URL
      SHA256
      HEADER
      SOURCE_SUBDIR
      PATCHES
      TRANSFORMS
  )
    set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_${field}" "${pkg_${field}}")
  endforeach()
  # Register the fallback recipe before enabling the installed probe.
  shuttle_require_options("${name}" ${pkg_OPTIONS})
  set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_PREFER_INSTALLED" "${pkg_PREFER_INSTALLED}")
  if(DEFINED _shuttle_binding AND _shuttle_binding STREQUAL key)
    set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_RELEASE" "${pkg_VERSION}")
  endif()
  if(NOT pkg_GIT_REF STREQUAL "" AND NOT CMAKE_SCRIPT_MODE_FILE)
    _shuttle_git_pin("${key}")
  endif()
  if(SHUTTLE_GRAPH_LOCK)
    _shuttle_check_locked_input("${key}" "${pkg_ID}")
  endif()
  if(pkg_TARGET MATCHES "^[A-Za-z0-9_.:+-]+$")
    message(DEBUG "Shuttle: registered ${name} with target ${pkg_TARGET} (${pkg_SOURCE_ORIGIN})")
  endif()
  if(pkg_ALIASES)
    message(DEBUG "Shuttle: aliases for ${name} are ${pkg_ALIASES}")
  endif()
endfunction()

# Merge a batch against registered options. The same conflict rules apply to
# inspection and configuration. Only APPLY publishes the new requirements.
function(
  _shuttle_merge_options
  out
  key
  specs
  origins
  mode
)
  get_property(name GLOBAL PROPERTY "_SHUTTLE_${key}_NAME")
  get_property(state GLOBAL PROPERTY "_SHUTTLE_${key}_STATE")
  get_property(native GLOBAL PROPERTY "_SHUTTLE_${key}_PREFER_INSTALLED")
  get_property(backend GLOBAL PROPERTY "_SHUTTLE_${key}_BACKEND" SET)
  if(backend AND NOT specs STREQUAL "")
    message(FATAL_ERROR "Shuttle: backend package ${name} cannot accept source options")
  endif()
  get_property(names GLOBAL PROPERTY "_SHUTTLE_${key}_OPTIONS")
  foreach(option IN LISTS names)
    get_property(value_${option} GLOBAL PROPERTY "_SHUTTLE_${key}_OPTION_${option}")
    get_property(origin_${option} GLOBAL PROPERTY "_SHUTTLE_${key}_REQUESTER_${option}")
  endforeach()

  set(added "")
  get_property(required GLOBAL PROPERTY "_SHUTTLE_${key}_CONSTRAINED_OPTIONS")
  foreach(spec requester IN ZIP_LISTS specs origins)
    if(native OR NOT spec MATCHES "^([a-zA-Z_][a-zA-Z_0-9]*)=(.*)$")
      message(FATAL_ERROR "Shuttle: expected a source option NAME=value for ${name}, got ${spec}")
    endif()
    set(option "${CMAKE_MATCH_1}")
    set(value "${CMAKE_MATCH_2}")
    if(mode STREQUAL "APPLY" AND NOT _shuttle_binding STREQUAL key AND NOT option IN_LIST required)
      list(APPEND required "${option}")
    endif()
    if(option IN_LIST names)
      if(NOT value STREQUAL value_${option})
        set(origin "${origin_${option}}")
        _shuttle_record("${name}" CONFLICT "${spec} differs from ${origin}")
        message(FATAL_ERROR "Shuttle: conflicting option ${spec} for ${name} from ${requester}, previously ${value_${option}} from ${origin}")
      endif()
    else()
      if(state AND mode STREQUAL "APPLY")
        message(FATAL_ERROR "Shuttle: cannot add ${spec} after selecting ${name}")
      endif()
      set(value_${option} "${value}")
      set(origin_${option} "${requester}")
      list(APPEND names "${option}")
      list(APPEND added "${option}")
    endif()
  endforeach()

  if(mode STREQUAL "APPLY")
    set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_CONSTRAINED_OPTIONS" "${required}")
    foreach(option IN LISTS added)
      set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_OPTION_${option}" "${value_${option}}")
      set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_REQUESTER_${option}" "${origin_${option}}")
      set_property(GLOBAL APPEND PROPERTY "_SHUTTLE_${key}_OPTIONS" "${option}")
    endforeach()
  endif()
  set(pairs "")
  foreach(option IN LISTS names)
    list(APPEND pairs "${option}=${value_${option}}")
  endforeach()
  set(${out} "${pairs}" PARENT_SCOPE)
endfunction()

function(shuttle_require_options name)
  _shuttle_lookup(key "${name}")
  if(NOT key)
    message(FATAL_ERROR "Shuttle: unknown package ${name}")
  endif()
  set(origins "")
  foreach(spec IN LISTS ARGN)
    list(APPEND origins "${CMAKE_CURRENT_SOURCE_DIR}")
  endforeach()
  _shuttle_merge_options(unused "${key}" "${ARGN}" "${origins}" APPLY)
endfunction()

function(shuttle_register_source package source_dir target)
  _shuttle_register("${package}" SOURCE "${source_dir}" TARGET "${target}" ${ARGN})
endfunction()

function(shuttle_register_dependency name)
  _shuttle_register("${name}" ${ARGN})
endfunction()
