include_guard(GLOBAL)

function(_shuttle_validate_pin)
  if(DEFINED pkg_GIT_REPOSITORY AND NOT DEFINED pkg_URL AND NOT DEFINED pkg_SHA256 AND NOT DEFINED pkg_HEADER)
    string(LENGTH "${pkg_GIT_REVISION}" length)
    if(NOT length EQUAL 40 OR NOT pkg_GIT_REVISION MATCHES "^[0-9a-fA-F]+$")
      message(FATAL_ERROR "Shuttle: ${name} requires a full Git commit hash")
    endif()
  elseif(DEFINED pkg_URL AND NOT DEFINED pkg_GIT_REPOSITORY AND NOT DEFINED pkg_GIT_REVISION)
    string(LENGTH "${pkg_SHA256}" length)
    if(NOT length EQUAL 64 OR NOT pkg_SHA256 MATCHES "^[0-9a-fA-F]+$")
      message(FATAL_ERROR "Shuttle: ${name} requires a SHA256 checksum")
    endif()
  else()
    message(FATAL_ERROR "Shuttle: ${name} requires exactly one pinned source")
  endif()
  foreach(path IN ITEMS "${pkg_HEADER}" "${pkg_SOURCE_SUBDIR}")
    if(IS_ABSOLUTE "${path}" OR path MATCHES "(^|/)[.][.](/|$)" OR path MATCHES "[^a-zA-Z0-9_./+-]")
      message(FATAL_ERROR "Shuttle: invalid relative path '${path}' for ${name}")
    endif()
  endforeach()
  if(DEFINED pkg_HEADER AND DEFINED pkg_SOURCE_SUBDIR)
    message(FATAL_ERROR "Shuttle: HEADER cannot be combined with SOURCE_SUBDIR")
  endif()
endfunction()

function(_shuttle_git directory)
  # Never let git apply discover an enclosing checkout.
  cmake_path(GET directory PARENT_PATH ceiling)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E env "GIT_CEILING_DIRECTORIES=${ceiling}" -- "${GIT_EXECUTABLE}" ${ARGN}
    WORKING_DIRECTORY "${directory}"
    COMMAND_ERROR_IS_FATAL ANY
  )
endfunction()

function(_shuttle_populate entry)
  file(LOCK "${cache}/locks/${digest}.lock" GUARD FUNCTION TIMEOUT 180)
  if(EXISTS "${entry}/ready" AND IS_DIRECTORY "${entry}/src")
    file(READ "${entry}/ready" published)
    if(published STREQUAL digest)
      _shuttle_event("${NAME}" CACHE_HIT "prepared source")
      return()
    endif()
  endif()
  _shuttle_event("${NAME}" CACHE_MISS "no verified input")
  if(SHUTTLE_OFFLINE)
    message(FATAL_ERROR "Shuttle: offline cache miss for ${NAME} (${ID}) ${pin} at ${entry}. Set SHUTTLE_SOURCE_DIR_${NAME} to a prepared source directory.")
  endif()

  string(RANDOM nonce)
  set(stage "${cache}/stage/${digest}-${nonce}")
  set(tree "${stage}/entry/src")
  file(MAKE_DIRECTORY "${tree}")
  if(GIT_REPOSITORY OR PATCHES)
    find_package(Git REQUIRED)
  endif()
  if(GIT_REPOSITORY)
    _shuttle_git(
      "${stage}"
      clone
      --quiet
      --no-checkout
      --no-hardlinks
      --
      "${GIT_REPOSITORY}"
      checkout
    )
    _shuttle_git("${stage}/checkout" checkout --quiet --detach "${pin}")
    execute_process(
      COMMAND "${GIT_EXECUTABLE}" rev-parse HEAD
      WORKING_DIRECTORY "${stage}/checkout"
      OUTPUT_VARIABLE head
      OUTPUT_STRIP_TRAILING_WHITESPACE
      COMMAND_ERROR_IS_FATAL ANY
    )
    if(NOT head STREQUAL pin)
      message(FATAL_ERROR "Shuttle: ${NAME} checkout mismatch, expected ${pin}, got ${head}")
    endif()
    file(COPY "${stage}/checkout/" DESTINATION "${tree}" PATTERN ".git" EXCLUDE)
  else()
    file(DOWNLOAD "${URL}" "${stage}/download" STATUS status TLS_VERIFY ON)
    list(GET status 0 code)
    if(NOT code EQUAL 0)
      message(FATAL_ERROR "Shuttle: download failed for ${NAME}: ${status}")
    endif()
    file(SHA256 "${stage}/download" actual)
    if(NOT actual STREQUAL pin)
      message(FATAL_ERROR "Shuttle: HASH mismatch for ${NAME}: expected ${pin}, got ${actual}")
    endif()
    if(HEADER)
      get_filename_component(parent "${tree}/${HEADER}" DIRECTORY)
      file(MAKE_DIRECTORY "${parent}")
      file(RENAME "${stage}/download" "${tree}/${HEADER}")
    else()
      execute_process(
        COMMAND "${CMAKE_COMMAND}" -E tar xf "${stage}/download"
        WORKING_DIRECTORY "${tree}"
        COMMAND_ERROR_IS_FATAL ANY
      )
    endif()
  endif()
  foreach(patch IN LISTS PATCHES)
    _shuttle_git("${tree}" apply --no-index -- "${patch}")
  endforeach()
  file(WRITE "${stage}/entry/ready" "${digest}")
  if(EXISTS "${entry}")
    file(RENAME "${entry}" "${stage}/incomplete")
  endif()
  file(RENAME "${stage}/entry" "${entry}")
  file(REMOVE_RECURSE "${stage}")
endfunction()

function(_shuttle_source_info key)
  foreach(
    field
    IN
    ITEMS NAME ID GIT_REPOSITORY GIT_REVISION URL SHA256 HEADER PATCHES
  )
    get_property(${field} GLOBAL PROPERTY "_SHUTTLE_${key}_${field}")
  endforeach()
  string(TOLOWER "${GIT_REVISION}${SHA256}" pin)
  set(inputs "v1|${GIT_REPOSITORY}|${URL}|${pin}|${HEADER}")
  set(hashes "")
  foreach(patch IN LISTS PATCHES)
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${patch}")
    file(SHA256 "${patch}" hash)
    list(APPEND hashes "${hash}")
    string(APPEND inputs "|${hash}")
  endforeach()
  string(SHA256 digest "${inputs}")
  if(SHUTTLE_CACHE_DIR)
    file(REAL_PATH "${SHUTTLE_CACHE_DIR}" cache BASE_DIRECTORY "${CMAKE_BINARY_DIR}")
  else()
    set(cache "${CMAKE_BINARY_DIR}/_shuttle/cache")
  endif()
  set(entry "${cache}/sources/${digest}")
  foreach(
    field
    IN
    ITEMS NAME ID GIT_REPOSITORY GIT_REVISION URL SHA256 HEADER PATCHES pin cache digest entry hashes
  )
    set(${field} "${${field}}" PARENT_SCOPE)
  endforeach()
endfunction()

function(_shuttle_prepare_source key)
  _shuttle_source_info("${key}")
  file(MAKE_DIRECTORY "${cache}/locks" "${cache}/sources")
  _shuttle_populate("${entry}")
  set(entry "${entry}" PARENT_SCOPE)
  set(digest "${digest}" PARENT_SCOPE)
endfunction()

function(shuttle_prefetch)
  get_property(keys GLOBAL PROPERTY _SHUTTLE_KEYS)
  foreach(key IN LISTS keys)
    get_property(local GLOBAL PROPERTY "_SHUTTLE_${key}_SOURCE")
    if(NOT local)
      _shuttle_prepare_source("${key}")
    endif()
  endforeach()
endfunction()

function(_shuttle_acquire out key)
  _shuttle_prepare_source("${key}")

  # Isolate packages which generate files directly in their source trees.
  set(work "${CMAKE_BINARY_DIR}/_shuttle/work/${key}/${digest}")
  if(NOT EXISTS "${work}/ready")
    file(COPY "${entry}/src" DESTINATION "${work}")
    file(WRITE "${work}/ready" "${digest}")
  endif()
  set(${out} "${work}/src" PARENT_SCOPE)
endfunction()
