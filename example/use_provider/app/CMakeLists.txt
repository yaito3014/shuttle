find_package(codec REQUIRED CONFIG)

add_library(app INTERFACE)

target_link_libraries(app INTERFACE example::codec)
