find_package(CycleA CONFIG REQUIRED)

add_library(cycle_b INTERFACE)
add_library(fixture::cycle_b ALIAS cycle_b)
