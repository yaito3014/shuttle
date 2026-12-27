add_library(local_override INTERFACE)
add_library(fixture::override ALIAS local_override)
add_library(fixture::workspace ALIAS local_override)
