cmake_minimum_required(VERSION 3.24)
string(RANDOM nonce)
set(base "${CMAKE_CURRENT_BINARY_DIR}/bundle-${nonce}")
set(root "${base}/original")
set(dest "${base}/imported")
set(archive "${base}/sources.tar")
file(COPY "${repo}/example/use_provider/" DESTINATION "${root}")
file(WRITE "${base}/original.h" "#pragma once\n")
file(SHA256 "${base}/original.h" hash)
file(READ "${root}/workspace.json" json)
set(uri_root "${base}")
if(WIN32)
  set(uri_root "/${base}")
endif()
set(dep [=[{"target":"example::single","source":{"kind":"header","url":"file://@uri_root@/original.h","header":"single.h","sha256":"@hash@"}}]=])
string(CONFIGURE "${dep}" dep @ONLY)
string(JSON json SET "${json}" dependencies "{}")
string(JSON json SET "${json}" dependencies Single "${dep}")
file(WRITE "${root}/workspace.json" "${json}")
file(APPEND "${root}/app/CMakeLists.txt" "\nfind_package(Single REQUIRED)\ntarget_link_libraries(app PRIVATE example::single)\n")
file(APPEND "${root}/app/main.cpp" "\n#include <single.h>\n")
foreach(action IN ITEMS CREATE BUNDLE)
  execute_process(
    COMMAND
      "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" "-DSHUTTLE_ACTION=${action}" "-DSHUTTLE_BUNDLE=${archive}"
      "-DSHUTTLE_BUNDLE_INPUTS=app;viewer;codec;CMakeLists.txt" "-DSHUTTLE_CACHE_DIR=${base}/cache" -P "${repo}/cmake/ShuttleTool.cmake"
    COMMAND_ERROR_IS_FATAL ANY
  )
endforeach()
file(REMOVE_RECURSE "${root}" "${base}/cache")
file(REMOVE "${base}/original.h")
file(STRINGS "${archive}.sha256" sha)
set(import "${CMAKE_COMMAND}" "-DSHUTTLE_BUNDLE=${archive}" "-DSHUTTLE_DESTINATION=${dest}")
execute_process(COMMAND ${import} -DSHUTTLE_BUNDLE_SHA256=bad -P "${repo}/cmake/ShuttleImport.cmake" RESULT_VARIABLE result ERROR_VARIABLE error)
if(result EQUAL 0 OR EXISTS "${dest}" OR NOT error MATCHES "checksum mismatch")
  message(FATAL_ERROR "Invalid archive accepted")
endif()
execute_process(COMMAND ${import} "-DSHUTTLE_BUNDLE_SHA256=${sha}" -P "${repo}/cmake/ShuttleImport.cmake" COMMAND_ERROR_IS_FATAL ANY)
set(ENV{HOME} "${base}/empty-home")
file(MAKE_DIRECTORY "$ENV{HOME}")
foreach(entry IN ITEMS . app)
  set(build "${base}/consumer-${entry}")
  execute_process(
    COMMAND
      "${CMAKE_COMMAND}" -S "${dest}/workspace/${entry}" -B "${build}" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${dest}/provider/ShuttleProvider.cmake"
      "-DSHUTTLE_CACHE_DIR=${dest}/cache" "-DSHUTTLE_SOURCE_LOCK=${dest}/workspace/workspace.lock.json" -DSHUTTLE_CACHE_READ_ONLY=ON -DSHUTTLE_OFFLINE=ON
    COMMAND_ERROR_IS_FATAL ANY
  )
  execute_process(
    COMMAND "${CMAKE_COMMAND}" --build "${build}" --parallel 3
    COMMAND_ERROR_IS_FATAL ANY
  )
endforeach()
file(REMOVE_RECURSE "${base}")
