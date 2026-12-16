cmake_minimum_required(VERSION 3.24)

project(example LANGUAGES CXX)

shuttle_register_source(codec "${CMAKE_CURRENT_SOURCE_DIR}/codec" example::codec)

add_subdirectory(app)
