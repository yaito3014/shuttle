set(PACKAGE_VERSION 1.2)

# Admit the request to the config so it can report an unavailable selection.
if(NOT reject_in_version_file)
  set(PACKAGE_VERSION_EXACT TRUE)
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
