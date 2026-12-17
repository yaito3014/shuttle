include_guard(GLOBAL)

function(shuttle_export_bundle archive lock)
  get_property(backends GLOBAL PROPERTY _SHUTTLE_BACKENDS SET)
  get_property(plugins GLOBAL PROPERTY _SHUTTLE_USED_REGISTRY_PLUGIN SET)
  if(backends OR plugins)
    message(FATAL_ERROR "Shuttle: bundles cannot replay external plugins")
  endif()
  if(NOT IS_ABSOLUTE "${archive}" OR NOT SHUTTLE_BUNDLE_INPUTS)
    message(FATAL_ERROR "Shuttle: specify an absolute SHUTTLE_BUNDLE and relative SHUTTLE_BUNDLE_INPUTS")
  endif()
  shuttle_verify_sources("${lock}")
  set(SHUTTLE_VERIFY_CACHE ON)
  shuttle_prefetch()
  string(RANDOM nonce)
  set(stage "${archive}.${nonce}")
  file(MAKE_DIRECTORY "${stage}/workspace" "${stage}/cache/sources")
  file(COPY "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/../" DESTINATION "${stage}/provider" FILES_MATCHING PATTERN "*.cmake" PATTERN "*.cmake.in")
  file(COPY_FILE "${lock}" "${stage}/workspace/workspace.lock.json")
  get_property(manifests GLOBAL PROPERTY _SHUTTLE_WORKSPACES)
  get_property(catalogs GLOBAL PROPERTY _SHUTTLE_CATALOGS)
  get_property(downloads GLOBAL PROPERTY _SHUTTLE_REMOTE_CATALOGS)
  foreach(catalog IN LISTS downloads)
    file(COPY "${catalog}" DESTINATION "${stage}/cache/registries")
  endforeach()
  foreach(manifest IN LISTS manifests catalogs)
    if(IS_SYMLINK "${manifest}")
      message(FATAL_ERROR "Shuttle: symlinked registry or manifest in bundle")
    endif()
    file(RELATIVE_PATH rel "${SHUTTLE_WORKSPACE}" "${manifest}")
    list(APPEND SHUTTLE_BUNDLE_INPUTS "${rel}")
  endforeach()
  get_property(keys GLOBAL PROPERTY _SHUTTLE_KEYS)
  foreach(key IN LISTS keys)
    _shuttle_source_info("${key}")
    get_property(origin GLOBAL PROPERTY "_SHUTTLE_${key}_SOURCE_ORIGIN")
    if(origin STREQUAL "OVERRIDE")
      message(FATAL_ERROR "Shuttle: bundle requires canonical inputs for ${NAME}")
    endif()
    if(URL OR GIT_REPOSITORY)
      file(COPY "${entry}" DESTINATION "${stage}/cache/sources")
    endif()
    foreach(patch IN LISTS PATCHES TRANSFORMS)
      file(RELATIVE_PATH rel "${SHUTTLE_WORKSPACE}" "${patch}")
      if(IS_SYMLINK "${patch}")
        message(FATAL_ERROR "Shuttle: symlinked patch or transform in bundle")
      endif()
      list(APPEND SHUTTLE_BUNDLE_INPUTS "${rel}")
    endforeach()
  endforeach()
  foreach(input IN LISTS SHUTTLE_BUNDLE_INPUTS)
    if(IS_ABSOLUTE "${input}" OR input MATCHES "(^|/)[.][.]?(/|$)" OR input STREQUAL "")
      message(FATAL_ERROR "Shuttle: bundle input outside workspace or invalid: ${input}")
    endif()
    get_filename_component(parent "${input}" DIRECTORY)
    file(
      COPY "${SHUTTLE_WORKSPACE}/${input}"
      DESTINATION "${stage}/workspace/${parent}"
      PATTERN ".git"
      EXCLUDE
      PATTERN ".env*"
      EXCLUDE
      PATTERN "CMakeFiles"
      EXCLUDE
      PATTERN "CMakeCache.txt"
      EXCLUDE
      PATTERN "build"
      EXCLUDE
      PATTERN "_shuttle"
      EXCLUDE
    )
  endforeach()
  _shuttle_check_links("${stage}")
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E tar cf "${stage}/bundle.tar" provider workspace cache
    WORKING_DIRECTORY "${stage}"
    COMMAND_ERROR_IS_FATAL ANY
  )
  _shuttle_check_archive("${stage}/bundle.tar")
  file(RENAME "${stage}/bundle.tar" "${archive}")
  file(SHA256 "${archive}" sha)
  file(WRITE "${archive}.sha256" "${sha}\n")
  message(VERBOSE "Shuttle: exported bundle ${archive}")
  file(REMOVE_RECURSE "${stage}")
endfunction()
