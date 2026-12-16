find_package(CycleB CONFIG REQUIRED)

add_library(cycle_a INTERFACE)
add_library(fixture::cycle_a ALIAS cycle_a)
