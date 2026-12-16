include_guard(GLOBAL)

function(_shuttle_check_archive archive)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E tar tf "${archive}"
    OUTPUT_VARIABLE listing
    RESULT_VARIABLE result
  )
  if(NOT result EQUAL 0 OR listing STREQUAL "" OR listing MATCHES "[][;\\\\]")
    message(FATAL_ERROR "Shuttle: invalid archive or unsupported member name")
  endif()
  string(REPLACE "\n" ";" paths "${listing}")
  foreach(path IN LISTS paths)
    if(path MATCHES "^/|[\\\\:]|(^|/)[.][.](/|$)")
      message(FATAL_ERROR "Shuttle: unsafe archive member ${path}")
    endif()
  endforeach()
endfunction()

function(_shuttle_tree_files out root)
  # The root is a literal path, never a user-supplied glob.
  string(REGEX REPLACE "[][?*]" "[\\0]" glob "${root}")
  file(GLOB_RECURSE paths LIST_DIRECTORIES FALSE RELATIVE "${root}" "${glob}/*")
  # An unmatched bracket or trailing backslash can hide subsequent list items.
  if(paths MATCHES "[][\\\\\r\n]")
    message(FATAL_ERROR "Shuttle: unsupported tree member name")
  endif()
  set(${out} "${paths}" PARENT_SCOPE)
endfunction()

function(_shuttle_check_links root)
  _shuttle_tree_files(paths "${root}")
  file(REAL_PATH "${root}" base)
  foreach(path IN LISTS paths)
    set(path "${root}/${path}")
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
