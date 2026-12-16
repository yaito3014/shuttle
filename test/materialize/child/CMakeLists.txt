if(fixture_case STREQUAL "Options")
  if(
    NOT source STREQUAL "upstream"
    OR NOT binary STREQUAL "private"
    OR NOT adapter STREQUAL "local"
    OR NOT key STREQUAL "variable"
    OR NOT FEATURE
    OR FEATURE_ORIGIN
  )
    message(FATAL_ERROR "Source option lost or overwritten")
  endif()
endif()
add_library(child INTERFACE)
add_library(fixture::child ALIAS child)
