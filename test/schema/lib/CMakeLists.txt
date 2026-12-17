add_library(actual INTERFACE)
add_library(demo::codec ALIAS actual)
add_library(demo::actual ALIAS actual)
