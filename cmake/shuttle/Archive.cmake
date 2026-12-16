include_guard(GLOBAL)

function(_shuttle_check_archive archive)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E tar tf "${archive}"
    OUTPUT_VARIABLE listing
    RESULT_VARIABLE result
  )
  if(NOT result EQUAL 0 OR listing STREQUAL "" OR listing MATCHES ";")
    message(FATAL_ERROR "Shuttle: invalid archive or unsupported member name")
  endif()
  string(REPLACE "\n" ";" paths "${listing}")
  foreach(path IN LISTS paths)
    if(path MATCHES "^/|[\\\\:]|(^|/)[.][.](/|$)")
      message(FATAL_ERROR "Shuttle: unsafe archive member ${path}")
    endif()
  endforeach()
endfunction()

function(_shuttle_check_links root)
  file(GLOB_RECURSE paths LIST_DIRECTORIES FALSE "${root}/*")
  file(REAL_PATH "${root}" base)
  foreach(path IN LISTS paths)
    if(IS_SYMLINK "${path}")
      file(READ_SYMLINK "${path}" link)
      file(REAL_PATH "${path}" resolved)
      cmake_path(IS_PREFIX base "${resolved}" NORMALIZE inside)
      if(IS_ABSOLUTE "${link}" OR NOT inside OR NOT EXISTS "${path}")
        message(FATAL_ERROR "Shuttle: invalid or escaping link in archive ${path}")
      endif()
    endif()
  endforeach()
endfunction()
