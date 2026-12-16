cmake_minimum_required(VERSION 3.24)
set(root "${CMAKE_CURRENT_BINARY_DIR}/entries")
set(example "${root}/source")
file(COPY "${repo}/example/use_provider/" DESTINATION "${example}")
foreach(mode IN ITEMS root nested embedded)
  set(source "${example}")
  set(hook "${repo}/cmake/ShuttleProvider.cmake")
  if(mode STREQUAL "nested")
    set(source "${example}/app")
  elseif(mode STREQUAL "embedded")
    set(source "${CMAKE_CURRENT_LIST_DIR}")
    set(hook "${source}/Parent.cmake")
  endif()
  execute_process(
    COMMAND
      "${CMAKE_COMMAND}" -S "${source}" -B "${root}/${mode}" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${hook}" "-Dexample=${example}"
      "-Dmodule=${repo}/cmake/Shuttle.cmake"
    COMMAND_ERROR_IS_FATAL ANY
  )
  execute_process(
    COMMAND "${CMAKE_COMMAND}" --build "${root}/${mode}" --parallel 4
    COMMAND_ERROR_IS_FATAL ANY
  )
endforeach()
execute_process(
  COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${root}/nested" -C Debug --output-on-failure
  COMMAND_ERROR_IS_FATAL ANY
)

file(GLOB_RECURSE headers "${root}/root/_shuttle/build/*/include/codec/version.hpp")
list(LENGTH headers count)
if(NOT count EQUAL 1)
  message(FATAL_ERROR "Expected one generated version header")
endif()
file(TIMESTAMP "${headers}" before "%s.%f")
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${root}/root" --parallel 4
  COMMAND_ERROR_IS_FATAL ANY
)
file(TIMESTAMP "${headers}" after "%s.%f")
if(NOT before STREQUAL after)
  message(FATAL_ERROR "No-op build regenerated the header")
endif()
file(APPEND "${example}/codec/Generate.cmake" "\nfile(APPEND \"\${output}\" \"// regenerated\")\n")
execute_process(
  COMMAND "${CMAKE_COMMAND}" --build "${root}/root" --parallel 4
  COMMAND_ERROR_IS_FATAL ANY
)
file(READ "${headers}" contents)
if(NOT contents MATCHES "regenerated")
  message(FATAL_ERROR "Changed generator did not regenerate header")
endif()
