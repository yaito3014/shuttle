function(check_settings_directory context)
  string(JSON name GET "${context}" name)
  string(JSON directory ERROR_VARIABLE missing GET "${context}" settings_directory)
  if(name STREQUAL "configured")
    file(REAL_PATH "${SETTINGS_ROOT}/nested" expected)
    if(NOT directory STREQUAL expected)
      message(FATAL_ERROR "Expected settings declared in ${expected}, got ${context}")
    endif()
  elseif(NOT missing)
    message(FATAL_ERROR "Unexpected settings directory in ${context}")
  endif()
endfunction()

function(settings_resolve out requests context)
  check_settings_directory("${context}")
  string(JSON package MEMBER "${requests}" 0)
  set(graph [[{"packages":{}}]])
  string(JSON graph SET "${graph}" packages "${package}" [["1.0"]])
  set(${out} "${graph}" PARENT_SCOPE)
endfunction()

function(settings_check out requests graph context)
  check_settings_directory("${context}")
  set(${out} TRUE PARENT_SCOPE)
endfunction()

function(settings_materialize out requests graph context)
  check_settings_directory("${context}")
  string(JSON package MEMBER "${requests}" 0)
  add_library("${package}::${package}" INTERFACE IMPORTED GLOBAL)
  set(${out} TRUE PARENT_SCOPE)
endfunction()

foreach(name IN ITEMS configured unconfigured)
  shuttle_register_backend(
    NAME
    "${name}"
    API_VERSION
    1
    RESOLVE
    settings_resolve
    VERIFY
    settings_check
    MATERIALIZE
    settings_materialize
    PREFETCH
    settings_check
  )
endforeach()
