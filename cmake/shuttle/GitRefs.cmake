include_guard(GLOBAL)

# Syntax is checked for every candidate, including those excluded by when.
# No Git command is needed to plan a workspace or replay a cached lock.
function(_shuttle_git_selector out fields name)
  list(FILTER fields INCLUDE REGEX "^(revision|tag|branch)$")
  list(LENGTH fields count)
  if(NOT count EQUAL 1)
    message(FATAL_ERROR "Shuttle: ${name} requires exactly one of revision, tag or branch")
  endif()
  set(${out} "${fields}" PARENT_SCOPE)
endfunction()

function(_shuttle_check_commit pin name)
  string(LENGTH "${pin}" length)
  if(NOT length EQUAL 40 OR NOT pin MATCHES "^[0-9a-fA-F]+$")
    message(FATAL_ERROR "Shuttle: ${name} requires a full Git commit hash")
  endif()
endfunction()

function(_shuttle_validate_git out)
  set(fields "")
  foreach(keyword IN ITEMS REVISION TAG BRANCH)
    if(DEFINED pkg_GIT_${keyword})
      string(TOLOWER "${keyword}" field)
      list(APPEND fields "${field}")
    endif()
  endforeach()
  _shuttle_git_selector(selector "${fields}" "${name}")
  if(selector STREQUAL "revision")
    _shuttle_check_commit("${pkg_GIT_REVISION}" "${name}")
    set(${out} "" PARENT_SCOPE)
    return()
  endif()
  if(selector STREQUAL "tag")
    set(namespace tags)
    string(CONCAT short "${pkg_GIT_TAG}")
  else()
    set(namespace heads)
    string(CONCAT short "${pkg_GIT_BRANCH}")
  endif()
  if(NOT short MATCHES "^[a-zA-Z0-9_+@][a-zA-Z0-9_+@./-]*$" OR short MATCHES "^refs/|[.][.]|//|/[.]|[.]lock(/|$)|[./]$")
    message(FATAL_ERROR "Shuttle: invalid Git ${selector} name for ${name}")
  endif()
  set(${out} "refs/${namespace}/${short}" PARENT_SCOPE)
endfunction()

# Git hooks can export paths into the caller's repository. Keep those paths
# out of probes and checkouts while preserving user transport configuration.
function(_shuttle_git_command out)
  set(env ${ARGN})
  foreach(
    var
    IN
    ITEMS
      GIT_DIR
      GIT_COMMON_DIR
      GIT_WORK_TREE
      GIT_INDEX_FILE
      GIT_OBJECT_DIRECTORY
      GIT_ALTERNATE_OBJECT_DIRECTORIES
      GIT_SHALLOW_FILE
      GIT_GRAFT_FILE
      GIT_PREFIX
      GIT_IMPLICIT_WORK_TREE
      GIT_REPLACE_REF_BASE
  )
    if(DEFINED ENV{${var}})
      list(APPEND env "--unset=${var}")
    endif()
  endforeach()
  if(env)
    set(
      ${out}
      "${CMAKE_COMMAND}"
      -E
      env
      ${env}
      --
      "${GIT_EXECUTABLE}"
      PARENT_SCOPE
    )
  else()
    set(${out} "${GIT_EXECUTABLE}" PARENT_SCOPE)
  endif()
endfunction()

function(
  _shuttle_git_ref_object
  out
  git
  name
  repository
  ref
)
  # Even a fully qualified fetch can match refs/tags/refs/heads/<name>.
  # Match the exact advertised name and fetch its object by ID.
  execute_process(
    COMMAND ${git} ls-remote --refs --exit-code -- "${repository}" "${ref}"
    RESULT_VARIABLE status
    OUTPUT_VARIABLE advertised
    ERROR_QUIET
  )
  string(REPLACE "." "[.]" pattern "${ref}")
  string(REPLACE "+" "[+]" pattern "${pattern}")
  if(NOT status EQUAL 0 OR NOT advertised MATCHES "(^|\n)([0-9a-f]+)\t${pattern}(\n|$)")
    message(FATAL_ERROR "Shuttle: cannot resolve ${ref} for ${name}. Check the ref and repository access.")
  endif()
  set(${out} "${CMAKE_MATCH_2}" PARENT_SCOPE)
endfunction()

# A ref can point to a tree or blob, even after peeling an annotated tag.
# Fetch just the requested ref and require a commit before publishing a pin.
function(_shuttle_git_probe out name repository ref)
  find_package(Git REQUIRED QUIET)
  _shuttle_git_command(git)
  message(VERBOSE "Shuttle: resolving ${ref} for ${name}")
  _shuttle_git_ref_object(object "${git}" "${name}" "${repository}" "${ref}")
  _shuttle_cache_root(cache)
  string(RANDOM nonce)
  set(probe "${cache}/stage/ref-${nonce}")
  execute_process(
    COMMAND ${git} init --quiet --bare "${probe}"
    COMMAND_ERROR_IS_FATAL ANY
  )
  execute_process(
    COMMAND
      ${git} -C "${probe}" -c "remote.origin.url=${repository}" fetch --quiet --depth=1 --no-tags --no-recurse-submodules --filter=tree:0 origin "${object}"
    RESULT_VARIABLE fetched
    ERROR_QUIET
    OUTPUT_QUIET
  )
  if(fetched EQUAL 0)
    execute_process(
      COMMAND ${git} -C "${probe}" rev-parse --verify "FETCH_HEAD^{commit}"
      RESULT_VARIABLE peeled
      OUTPUT_VARIABLE pin
      OUTPUT_STRIP_TRAILING_WHITESPACE
      ERROR_QUIET
    )
  endif()
  file(REMOVE_RECURSE "${probe}")
  if(NOT fetched EQUAL 0)
    message(FATAL_ERROR "Shuttle: cannot fetch ${ref} for ${name} at ${object}")
  elseif(NOT peeled EQUAL 0)
    message(FATAL_ERROR "Shuttle: ${ref} for ${name} does not point to a commit")
  endif()
  _shuttle_check_commit("${pin}" "${name}")
  set(${out} "${pin}" PARENT_SCOPE)
endfunction()

function(_shuttle_git_lookup out name repository ref)
  if(SHUTTLE_OFFLINE OR SHUTTLE_CACHE_READ_ONLY OR SHUTTLE_MIRROR)
    message(FATAL_ERROR "Shuttle: cannot resolve ${ref} for ${name} offline, read-only or through a commit mirror. Supply a lock.")
  endif()
  string(SHA256 identity "${repository}|${ref}")
  get_property(known GLOBAL PROPERTY "_SHUTTLE_REF_${identity}" SET)
  if(known)
    get_property(pin GLOBAL PROPERTY "_SHUTTLE_REF_${identity}")
  else()
    _shuttle_git_probe(pin "${name}" "${repository}" "${ref}")
    set_property(GLOBAL PROPERTY "_SHUTTLE_REF_${identity}" "${pin}")
  endif()
  set(${out} "${pin}" PARENT_SCOPE)
endfunction()

# Match old tags by repository and ref, even across package renames.
function(_shuttle_git_previous_tags path)
  _shuttle_read_document(lock "${path}")
  if(ARGV1 STREQUAL "GRAPH")
    _shuttle_json_field(lock "${lock}" inputs OBJECT "${path}")
  endif()
  string(JSON schema ERROR_VARIABLE error GET "${lock}" schema)
  if(error OR NOT schema STREQUAL "1")
    message(FATAL_ERROR "Shuttle: invalid source lock in ${path}")
  endif()
  _shuttle_json_field(sources "${lock}" sources OBJECT "${path}")
  _shuttle_manifest_keys(ids "${sources}")
  foreach(id IN LISTS ids)
    string(JSON ref ERROR_VARIABLE absent GET "${sources}" "${id}" ref)
    if(absent OR NOT ref MATCHES "^refs/tags/")
      continue()
    endif()
    string(JSON record GET "${sources}" "${id}")
    _shuttle_json_field(repository "${record}" location STRING "${id}")
    _shuttle_json_field(pin "${record}" pin STRING "${id}")
    _shuttle_check_commit("${pin}" "${id}")
    string(SHA256 identity "${repository}|${ref}")
    get_property(previous GLOBAL PROPERTY "_SHUTTLE_TAG_${identity}")
    if(DEFINED previous AND NOT previous STREQUAL pin)
      message(FATAL_ERROR "Shuttle: inconsistent pins for ${ref} in ${path}")
    endif()
    set_property(GLOBAL PROPERTY "_SHUTTLE_TAG_${identity}" "${pin}")
  endforeach()
endfunction()

function(
  _shuttle_git_check_tag
  name
  repository
  ref
  pin
  previous
)
  if(NOT ref MATCHES "^refs/tags/")
    return()
  endif()
  if(previous STREQUAL "")
    string(SHA256 identity "${repository}|${ref}")
    get_property(previous GLOBAL PROPERTY "_SHUTTLE_TAG_${identity}")
  endif()
  if(DEFINED previous AND NOT previous STREQUAL pin)
    get_property(accept GLOBAL PROPERTY _SHUTTLE_ACCEPT_MOVED_TAGS)
    if(NOT accept)
      message(FATAL_ERROR "Shuttle: moved tag ${ref} for ${name}: ${previous} -> ${pin}. Review the change before setting SHUTTLE_ACCEPT_MOVED_TAGS=ON.")
    endif()
    message(STATUS "Shuttle: accepting moved tag ${ref} for ${name}: ${previous} -> ${pin}")
  endif()
endfunction()

# Keep verifying an implicit source lock if the last mutable ref was removed.
function(_shuttle_git_default_lock path)
  if(SHUTTLE_SOURCE_LOCK OR CMAKE_SCRIPT_MODE_FILE OR NOT EXISTS "${path}")
    return()
  endif()
  _shuttle_read_document(lock "${path}")
  string(JSON sources ERROR_VARIABLE missing GET "${lock}" sources)
  if(missing)
    return()
  endif()
  _shuttle_manifest_keys(ids "${sources}")
  foreach(id IN LISTS ids)
    string(JSON ref ERROR_VARIABLE absent GET "${sources}" "${id}" ref)
    if(NOT absent)
      set(SHUTTLE_SOURCE_LOCK "${path}" PARENT_SCOPE)
      return()
    endif()
  endforeach()
endfunction()

# Local pins belong to this build tree. A different repository or selector
# gets a different entry, even for the same package name.
function(_shuttle_git_local_pin out name repository ref)
  set(policy "${SHUTTLE_GIT_REF_POLICY}")
  if(policy STREQUAL "")
    string(CONCAT ci "$ENV{CI}")
    if(ci)
      set(policy LOCKED)
    else()
      set(policy AUTO)
    endif()
  endif()
  if(policy STREQUAL "LOCKED")
    message(FATAL_ERROR "Shuttle: ${name} requires a source or resolution lock for ${ref} in LOCKED mode. Run shuttle lock.")
  elseif(NOT policy MATCHES "^(AUTO|FLOATING)$")
    message(FATAL_ERROR "Shuttle: invalid SHUTTLE_GIT_REF_POLICY ${policy}")
  endif()
  string(SHA256 identity "${repository}|${ref}")
  set(path "${CMAKE_BINARY_DIR}/_shuttle/git-refs.json")
  set(pins "{}")
  set(pin "")
  if(EXISTS "${path}")
    file(READ "${path}" pins)
    string(JSON type ERROR_VARIABLE missing TYPE "${pins}" "${identity}")
    if(NOT missing)
      _shuttle_json_field(pin "${pins}" "${identity}" STRING "build-local Git pins")
      _shuttle_check_commit("${pin}" "${name}")
    endif()
  endif()
  if(pin STREQUAL "" OR (policy STREQUAL "FLOATING" AND NOT SHUTTLE_OFFLINE AND NOT SHUTTLE_CACHE_READ_ONLY AND NOT SHUTTLE_MIRROR))
    set(previous "${pin}")
    _shuttle_git_lookup(pin "${name}" "${repository}" "${ref}")
    _shuttle_git_check_tag("${name}" "${repository}" "${ref}" "${pin}" "${previous}")
    string(JSON pins SET "${pins}" "${identity}" "\"${pin}\"")
    _shuttle_write_lock("${path}" UPDATE "${pins}")
  endif()
  set(${out} "${pin}" PARENT_SCOPE)
endfunction()

# An explicit update is the only operation that refreshes a workspace pin.
# Script commands defer pinning until they read or write the source lock.
function(_shuttle_git_pin key)
  get_property(revision GLOBAL PROPERTY "_SHUTTLE_${key}_GIT_REVISION")
  if(NOT revision STREQUAL "")
    return()
  endif()
  get_property(name GLOBAL PROPERTY "_SHUTTLE_${key}_NAME")
  get_property(id GLOBAL PROPERTY "_SHUTTLE_${key}_ID")
  get_property(repository GLOBAL PROPERTY "_SHUTTLE_${key}_GIT_REPOSITORY")
  get_property(ref GLOBAL PROPERTY "_SHUTTLE_${key}_GIT_REF")
  get_property(root GLOBAL PROPERTY _SHUTTLE_ROOT)
  if(NOT root)
    set(root "${CMAKE_SOURCE_DIR}")
  endif()
  if(repository MATCHES "://[^/]*@|[?]")
    message(FATAL_ERROR "Shuttle: use credential-free Git repositories for ${name}")
  elseif(NOT IS_ABSOLUTE "${repository}" AND NOT repository MATCHES "^[^/]+:")
    message(FATAL_ERROR "Shuttle: use an absolute Git repository path or URL for ${name}")
  endif()
  get_property(refresh GLOBAL PROPERTY _SHUTTLE_GIT_REFRESH SET)
  get_property(replay GLOBAL PROPERTY _SHUTTLE_LOCKED_GRAPH SET)
  set(path "${SHUTTLE_SOURCE_LOCK}")
  if(path STREQUAL "" AND EXISTS "${root}/workspace.lock.json")
    set(path "${root}/workspace.lock.json")
  endif()
  if(refresh)
    _shuttle_git_lookup(pin "${name}" "${repository}" "${ref}")
  elseif(NOT path STREQUAL "" OR replay)
    if(NOT path STREQUAL "")
      if(NOT EXISTS "${path}")
        message(FATAL_ERROR "Shuttle: missing source lock ${path}")
      endif()
      set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${path}")
      _shuttle_read_document(lock "${path}")
    else()
      get_property(graph GLOBAL PROPERTY _SHUTTLE_LOCKED_GRAPH)
      string(JSON lock GET "${graph}" inputs)
    endif()
    string(JSON record ERROR_VARIABLE missing GET "${lock}" sources "${id}")
    string(JSON old_ref ERROR_VARIABLE absent GET "${record}" ref)
    string(JSON location ERROR_VARIABLE error GET "${record}" location)
    if(missing OR absent OR error OR NOT old_ref STREQUAL ref OR NOT location STREQUAL repository)
      message(FATAL_ERROR "Shuttle: missing or stale locked Git ref ${ref} for ${id}. Run shuttle update.")
    endif()
    _shuttle_json_field(pin "${record}" pin STRING "${id}")
    _shuttle_check_commit("${pin}" "${name}")
  else()
    if(CMAKE_SCRIPT_MODE_FILE)
      message(FATAL_ERROR "Shuttle: missing Git pin for ${name}. Run shuttle lock.")
    endif()
    _shuttle_git_local_pin(pin "${name}" "${repository}" "${ref}")
  endif()
  _shuttle_git_check_tag("${name}" "${repository}" "${ref}" "${pin}" "")
  message(DEBUG "Shuttle: ${name} ${ref} pinned to ${pin}")
  set_property(GLOBAL PROPERTY "_SHUTTLE_${key}_GIT_REVISION" "${pin}")
endfunction()
