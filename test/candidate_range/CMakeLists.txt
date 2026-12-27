cmake_minimum_required(VERSION 3.24)
project(CandidateRange LANGUAGES NONE)

if(fixture_case STREQUAL "Locked")
  shuttle_source_lock(lock)
  set(path "${CMAKE_CURRENT_BINARY_DIR}/source.lock.json")
  file(WRITE "${path}" "${lock}")
  shuttle_verify_sources("${path}")
  find_package(Catch2 3.14...3.16 QUIET CONFIG)
  if(Catch2_FOUND OR TARGET Catch2::Catch2)
    message(FATAL_ERROR "Replaced a verified source")
  endif()
  return()
endif()

find_package(Catch2 3.14...3.16 REQUIRED CONFIG)
if(NOT Catch2_VERSION STREQUAL "3.15.3" OR NOT TARGET Catch2::Catch2)
  message(FATAL_ERROR "Expected Catch2 3.15.3, got ${Catch2_VERSION}")
endif()
shuttle_source_lock(lock)
string(JSON release GET "${lock}" sources Catch2 release)
if(NOT release STREQUAL "3.15.3")
  message(FATAL_ERROR "Unexpected Catch2 release in source lock: ${release}")
endif()

find_package(Catch2 3.16...<4 QUIET CONFIG)
if(Catch2_FOUND)
  message(FATAL_ERROR "A later range replaced an existing Catch2 target")
endif()

shuttle_register_candidates(Base [[{"versions":{"1":{"path":"source"},"2":{"path":"source"}}}]])
shuttle_register_candidates(
  Client
  [[{"aliases":["Alternate"],"versions":{
    "3.0":{"path":"../candidates/rejected","options":["MODE=default","KEEP=ON"]},
    "2.3":{"path":"../candidates/rejected","requires":{"Base":{"version":"1...<2"}}},
    "2.2":{"path":"../candidates/rejected","options":["KEEP=OFF"]},
    "2.1":{"path":"../workspace/source","target":"fixture::workspace","options":["MODE=alternative"]},
    "1.9":{"path":"../candidates/rejected"}
  }}]]
)
shuttle_register_candidates(Consumer [[{"versions":{"1":{"path":"source","requires":{"Alternate":{"version":"2"}}}}}]])
set(SHUTTLE_PIN_Pinned 3)
shuttle_register_candidates(Pinned [[{"versions":{"2":{"path":"source"},"3":{"path":"source"}}}]])
shuttle_select_candidates()
shuttle_require_options(Client KEEP=ON)

find_package(Pinned 2...<3 QUIET)
if(Pinned_FOUND)
  message(FATAL_ERROR "Replaced a pinned candidate")
endif()
find_package(Client 1...<2 QUIET)
if(Client_FOUND)
  message(FATAL_ERROR "Ignored a requirement on the package alias")
endif()
find_package(Client 2.2...<3 QUIET)
if(Client_FOUND OR TARGET fixture::workspace)
  message(FATAL_ERROR "Accepted a range requiring another package or option to change")
endif()
find_package(Alternate CONFIG 2...<3 REQUIRED)
find_package(Client 2.1 EXACT CONFIG REQUIRED)
shuttle_plan(plan)
string(JSON base GET "${plan}" packages Base version)
string(JSON options GET "${plan}" packages Client options)
if(NOT base STREQUAL "2" OR NOT Alternate_VERSION STREQUAL "2.1" OR NOT options STREQUAL "KEEP=ON;MODE=alternative")
  message(FATAL_ERROR "Unexpected selection after retry: ${plan}")
endif()
