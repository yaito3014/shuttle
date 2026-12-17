cmake_minimum_required(VERSION 3.24)
project(Scale LANGUAGES NONE)
string(TIMESTAMP start "%s%f" UTC)
foreach(i RANGE 1 ${count})
  shuttle_register_dependency(
    P${i}
    TARGET
    sample::p${i}
    URL
    "${url}"
    SHA256
    "${pin}"
    HEADER
    sample.h
  )
  find_package(P${i} REQUIRED)
endforeach()
string(TIMESTAMP first "%s%f" UTC)
foreach(round RANGE 1 4)
  foreach(i RANGE 1 ${count})
    find_package(P${i} QUIET REQUIRED)
  endforeach()
endforeach()
string(TIMESTAMP last "%s%f" UTC)
math(EXPR per_lookup "(${last}-${first}) / (4*${count})")
math(EXPR initial_ms "(${first}-${start}) / 1000")
file(WRITE "${CMAKE_BINARY_DIR}/metrics.cmake" "set(initial ${initial_ms})\nset(lookup ${per_lookup})\n")
