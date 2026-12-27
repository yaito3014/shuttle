cmake_minimum_required(VERSION 3.24)
find_package(Git REQUIRED)
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/cache-${nonce}")
set(src "${CMAKE_CURRENT_LIST_DIR}")
file(MAKE_DIRECTORY "${root}/repo" "${root}/package")
file(WRITE "${root}/repo/CMakeLists.txt" "add_library(git_fixture INTERFACE)\n")
foreach(args IN ITEMS "init;-q" "add;CMakeLists.txt" "commit;-qm;fixture")
  execute_process(
    COMMAND "${GIT_EXECUTABLE}" -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false ${args}
    WORKING_DIRECTORY "${root}/repo"
    COMMAND_ERROR_IS_FATAL ANY
  )
endforeach()
execute_process(
  COMMAND "${GIT_EXECUTABLE}" rev-parse HEAD
  WORKING_DIRECTORY "${root}/repo"
  OUTPUT_VARIABLE revision
  OUTPUT_STRIP_TRAILING_WHITESPACE
  COMMAND_ERROR_IS_FATAL ANY
)

file(WRITE "${root}/package/CMakeLists.txt" "add_library(unpatched INTERFACE)\n")
execute_process(
  COMMAND "${CMAKE_COMMAND}" -E tar cf source.tar package
  WORKING_DIRECTORY "${root}"
  COMMAND_ERROR_IS_FATAL ANY
)
file(SHA256 "${root}/source.tar" archive)
file(WRITE "${root}/single.h" "/* single */\n")
file(SHA256 "${root}/single.h" header)
set(uri_root "${root}")
if(WIN32)
  set(uri_root "/${root}")
endif()
configure_file("${src}/workspace.json.in" "${root}/workspace.json" @ONLY)
configure_file("${src}/name.patch" "${root}/name.patch" COPYONLY)

set(
  configure
  "${CMAKE_COMMAND}"
  --log-level=ERROR
  -S
  "${src}"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}"
  "-DSHUTTLE_CACHE_DIR=${root}/shared"
  "-DSHUTTLE_WORKSPACE=${root}"
)
function(expect_failure reason)
  execute_process(
    COMMAND ${configure} -B "${root}/fail" --fresh ${ARGN}
    RESULT_VARIABLE result
    OUTPUT_VARIABLE output
    ERROR_VARIABLE output
  )
  if(result EQUAL 0 OR NOT output MATCHES "${reason}")
    message(FATAL_ERROR "Expected ${reason}, got ${output}")
  endif()
endfunction()
expect_failure("offline cache miss" -DSHUTTLE_OFFLINE=ON)
expect_failure("full Git commit hash" -Dbad_pin=ON)
expect_failure("HASH mismatch" "-Dbad_url=file://${uri_root}/single.h")

get_filename_component(modules "${provider}" DIRECTORY)
set(tool "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" "-DSHUTTLE_CACHE_DIR=${root}/shared")
function(action name)
  execute_process(
    COMMAND ${tool} "-DSHUTTLE_ACTION=${name}" ${ARGN} -P "${modules}/ShuttleTool.cmake"
    COMMAND_ERROR_IS_FATAL ANY
  )
endfunction()
action(CREATE "-DSHUTTLE_SOURCE_LOCK=${root}/custom.lock.json")
action(CREATE)
file(SHA256 "${root}/workspace.lock.json" initial)
action(UPDATE)
action(VERIFY)
file(SHA256 "${root}/workspace.lock.json" updated)
if(NOT updated STREQUAL initial)
  message(FATAL_ERROR "No-op update changed source lock")
endif()
file(APPEND "${root}/name.patch" "\n")
expect_failure("stale source Archive changed patches" "-DSHUTTLE_SOURCE_LOCK=${root}/workspace.lock.json")
configure_file("${src}/name.patch" "${root}/name.patch" COPYONLY)
list(APPEND configure "-DSHUTTLE_SOURCE_LOCK=${root}/workspace.lock.json")

# execute_process starts pipeline members concurrently.
execute_process(
  COMMAND "${CMAKE_COMMAND}" "-Dconfigure=${configure}" "-Dbuild=${root}/one" -P "${src}/../common/ConfigureWorker.cmake"
  COMMAND "${CMAKE_COMMAND}" "-Dconfigure=${configure}" "-Dbuild=${root}/two" -P "${src}/../common/ConfigureWorker.cmake"
  COMMAND_ERROR_IS_FATAL ANY
)
file(GLOB entries "${root}/shared/sources/*")
list(LENGTH entries count)
if(NOT count EQUAL 3)
  message(FATAL_ERROR "Expected exactly three cache entries, got ${count}")
endif()
foreach(entry IN LISTS entries)
  if(EXISTS "${entry}/src/package/mutation" OR NOT EXISTS "${entry}/ready")
    message(FATAL_ERROR "Shared cache entry was incomplete or modified")
  endif()
endforeach()
list(GET entries 0 incomplete)
file(RENAME "${incomplete}/ready" "${incomplete}/interrupted")
expect_failure("offline cache miss" -DSHUTTLE_OFFLINE=ON)
action(PREFETCH)
execute_process(COMMAND ${configure} -B "${root}/repair" -DSHUTTLE_OFFLINE=ON COMMAND_ERROR_IS_FATAL ANY)
action(VERIFY_CACHE)
file(WRITE "${incomplete}/src/corrupt" "unexpected")
expect_failure("corrupt cache entry" -DSHUTTLE_CACHE_READ_ONLY=ON)
action(PREFETCH -DSHUTTLE_VERIFY_CACHE=ON)
action(VERIFY_CACHE)
file(MAKE_DIRECTORY "${root}/mirror")
file(COPY_FILE "${root}/source.tar" "${root}/mirror/${archive}")
file(COPY_FILE "${root}/single.h" "${root}/mirror/${header}")
file(COPY "${root}/repo/" DESTINATION "${root}/mirror/${revision}.git")
file(RENAME "${root}/repo" "${root}/moved")
file(RENAME "${root}/source.tar" "${root}/moved.tar")
file(RENAME "${root}/single.h" "${root}/moved.h")
action(PREFETCH "-DSHUTTLE_MIRROR=file://${uri_root}/mirror" "-DSHUTTLE_CACHE_DIR=${root}/other-cache")
execute_process(
  COMMAND ${configure} -B "${root}/offline" -DSHUTTLE_OFFLINE=ON -DSHUTTLE_CACHE_READ_ONLY=ON
  COMMAND_ERROR_IS_FATAL ANY
)
file(REMOVE_RECURSE "${root}")
