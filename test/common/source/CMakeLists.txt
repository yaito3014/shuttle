set_property(GLOBAL APPEND PROPERTY workspace_materializations "${CMAKE_CURRENT_BINARY_DIR}")

add_library(workspace_fixture INTERFACE)
add_library(fixture::workspace ALIAS workspace_fixture)
