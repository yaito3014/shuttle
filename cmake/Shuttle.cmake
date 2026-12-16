include_guard(GLOBAL)

if(CMAKE_VERSION VERSION_LESS "3.24")
  message(FATAL_ERROR "Shuttle requires CMake 3.24 or later")
endif()

include("${CMAKE_CURRENT_LIST_DIR}/shuttle/Resolver.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/shuttle/Workspace.cmake")

include("${CMAKE_CURRENT_LIST_DIR}/shuttle/Lock.cmake")

include("${CMAKE_CURRENT_LIST_DIR}/shuttle/Graph.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/shuttle/Replay.cmake")
if(SHUTTLE_GRAPH_LOCK AND NOT CMAKE_SCRIPT_MODE_FILE)
  if(NOT SHUTTLE_GRAPH_ACTION MATCHES "^(CREATE|UPDATE)$")
    message(FATAL_ERROR "Shuttle: select an explicit graph action")
  endif()
  cmake_language(DEFER CALL _shuttle_graph_finalize)
endif()
if(DEFINED SHUTTLE_WORKSPACE)
  shuttle_load_workspace("${SHUTTLE_WORKSPACE}")
endif()
