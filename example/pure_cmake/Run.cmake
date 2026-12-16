cmake_minimum_required(VERSION 3.24)
if(NOT DEFINED modules)
  file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}/../../cmake" modules)
endif()
set(
  isolation
  -DCMAKE_DISABLE_FIND_PACKAGE_Git=ON
  -DCMAKE_FIND_USE_CMAKE_ENVIRONMENT_PATH=OFF
  -DCMAKE_FIND_USE_CMAKE_SYSTEM_PATH=OFF
  -DCMAKE_FIND_USE_SYSTEM_ENVIRONMENT_PATH=OFF
)
if(NOT DEFINED _shuttle_demo_step)
  string(RANDOM nonce)
  set(root "${CMAKE_CURRENT_BINARY_DIR}/shuttle-pure-#%20-${nonce}")
  file(MAKE_DIRECTORY "${root}/empty")
  foreach(step IN ITEMS prepare consume)
    file(MAKE_DIRECTORY "${root}/${step}")
    execute_process(
      COMMAND
        "${CMAKE_COMMAND}" -E env "--unset=CMAKE_PROGRAM_PATH" "--unset=CMAKE_PREFIX_PATH" "PATH=${root}/empty" -- "${CMAKE_COMMAND}" ${isolation}
        "-Dmodules=${modules}" "-D_shuttle_demo_step=${step}" "-Droot=${root}" -P "${CMAKE_CURRENT_LIST_FILE}"
      WORKING_DIRECTORY "${root}/${step}"
      COMMAND_ERROR_IS_FATAL ANY
    )
  endforeach()
  file(REMOVE_RECURSE "${root}")
  message(STATUS "Verified pure CMake resolution, preparation and offline consumption")
  return()
endif()

if(NOT root MATCHES "/shuttle-pure-#%20-[A-Za-z0-9]+$" OR NOT CMAKE_CURRENT_BINARY_DIR STREQUAL "${root}/${_shuttle_demo_step}")
  message(FATAL_ERROR "Invoke Run.cmake without worker arguments")
endif()
set(SHUTTLE_WORKSPACE "${root}/workspace")
set(SHUTTLE_CACHE_DIR "${root}/sources")
set(SHUTTLE_SOURCE_LOCK "${root}/workspace/workspace.lock.json")
set(artifacts "${root}/artifacts")
find_program(
  unexpected
  NAMES git python python3 sh cmake NO_CACHE
)
if(unexpected OR NOT CMAKE_DISABLE_FIND_PACKAGE_Git OR DEFINED ENV{CMAKE_PROGRAM_PATH} OR DEFINED ENV{CMAKE_PREFIX_PATH})
  message(FATAL_ERROR "External tool discovery is still enabled")
endif()
if(_shuttle_demo_step STREQUAL "prepare")
  set(url "file://${root}/api.h")
  if(WIN32)
    set(url "file:///${root}/api.h")
  endif()
  string(REPLACE "%" "%25" url "${url}")
  string(REPLACE "#" "%23" url "${url}")
  string(REPLACE "?" "%3F" url "${url}")
  string(REPLACE "\"" "%22" url "${url}")
  string(REPLACE " " "%20" url "${url}")
  file(WRITE "${root}/api.h" "#define VALUE 1\n")
  file(SHA256 "${root}/api.h" pin)
  file(WRITE "${SHUTTLE_WORKSPACE}/consumer/CMakeLists.txt" "")
  file(
    WRITE "${SHUTTLE_WORKSPACE}/index.json"
    [[{
    "schema_version":1,"candidates":{"Client":{"versions":{
      "2":{"path":"absent","requires":{"Api":{"version":"2"}}},
      "1":{"path":"consumer","requires":{"Api":{"version":"1"}}}
    }}}
  }]]
  )
  set(fix [[{"path":"api.h","sha256":"@pin@","content":"#define VALUE 42\n"}]])
  set(
    workspace
    [[{
    "schema_version":1,"registries":{"local":{"path":"index.json"}},
    "dependencies":{"Api":{"version":"1","transforms":["fix.json"],
      "source":{"kind":"header","url":"@url@","header":"api.h","sha256":"@pin@"}}}
  }]]
  )
  foreach(input IN ITEMS workspace fix)
    string(CONFIGURE "${${input}}" json @ONLY)
    file(WRITE "${SHUTTLE_WORKSPACE}/${input}.json" "${json}")
  endforeach()
  foreach(action IN ITEMS CREATE PREFETCH)
    execute_process(
      COMMAND
        "${CMAKE_COMMAND}" ${isolation} "-DSHUTTLE_WORKSPACE=${SHUTTLE_WORKSPACE}" "-DSHUTTLE_ACTION=${action}" "-DSHUTTLE_CACHE_DIR=${SHUTTLE_CACHE_DIR}" -P
        "${modules}/ShuttleTool.cmake"
      COMMAND_ERROR_IS_FATAL ANY
    )
  endforeach()
  file(REMOVE "${root}/api.h")
else()
  set(SHUTTLE_CACHE_READ_ONLY ON)
endif()
set(SHUTTLE_OFFLINE ON)
include("${modules}/Shuttle.cmake")
shuttle_plan(graph)
string(JSON version GET "${graph}" packages Client version)
if(NOT version STREQUAL "1")
  message(FATAL_ERROR "Unexpected release ${version}")
endif()
shuttle_binary_key(key NAME Api SOURCE_ID example-v1 CONFIG Release VARIANT headers)
if(_shuttle_demo_step STREQUAL "prepare")
  shuttle_prepare_context(api Api TARGET)
  set(install "${root}/install")
  file(COPY "${api_SOURCE}/api.h" DESTINATION "${install}/include")
  file(WRITE "${install}/ApiConfig.cmake" [[set(Api_HEADER "${CMAKE_CURRENT_LIST_DIR}/include/api.h")]])
  shuttle_publish_binary(digest CACHE "${artifacts}" KEY "${key}" PREFIX "${install}")
  file(WRITE "${root}/trusted" "${digest}")
  file(REMOVE_RECURSE "${install}")
else()
  file(READ "${root}/trusted" digest)
  set(fresh "${root}/relocated")
  shuttle_restore_binary(CACHE "${artifacts}" KEY "${key}" PREFIX "${fresh}" SHA256 "${digest}")
  find_package(Api CONFIG REQUIRED PATHS "${fresh}" NO_DEFAULT_PATH)
  file(READ "${Api_HEADER}" contents)
  if(NOT contents STREQUAL "#define VALUE 42\n")
    message(FATAL_ERROR "Transformed file missing")
  endif()
endif()
