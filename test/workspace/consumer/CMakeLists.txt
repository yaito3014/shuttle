find_package(WorkspaceFixture CONFIG REQUIRED)

if(NOT WorkspaceFixture_FOUND OR NOT TARGET fixture::workspace)
  message(FATAL_ERROR "WorkspaceFixture must be available in ${CMAKE_CURRENT_BINARY_DIR}")
endif()
