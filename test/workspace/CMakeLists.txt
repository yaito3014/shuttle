cmake_minimum_required(VERSION 3.24)
project(ShuttleWorkspaceFixture LANGUAGES NONE)

shuttle_register_source(WorkspaceFixture ../common/source fixture::workspace ID example.workspace ALIASES WorkspaceAlias)
find_package(WorkspaceAlias CONFIG REQUIRED)

add_subdirectory(consumer first)
add_subdirectory(consumer second)

get_property(materializations GLOBAL PROPERTY workspace_materializations)
list(LENGTH materializations materialization_count)
if(NOT materialization_count EQUAL 1)
  message(FATAL_ERROR "Expected one workspace materialization, got ${materialization_count}")
endif()
