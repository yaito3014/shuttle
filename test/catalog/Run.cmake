cmake_minimum_required(VERSION 3.24)
include("${repo}/cmake/Shuttle.cmake")
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/catalog-${nonce}")
set(CMAKE_PREFIX_PATH "${root}/prefix")
set(dir "${CMAKE_PREFIX_PATH}/share/shuttle/registries")
file(WRITE "${dir}/local/CMakeLists.txt" "add_library(Local::Local INTERFACE IMPORTED)\n")
file(
  WRITE "${dir}/demo.json"
  [[{"schema_version":1,"candidates":{
"Local":{"versions":{"1":{"path":"local"}}},
"Ignored":{"versions":{"1":{"path":"absent"}}}
}}]]
)
shuttle_find_registry(index demo)
shuttle_import_registry(FILE "${index}" PACKAGES Local)
shuttle_select_candidates()
shuttle_source_lock(lock)
string(JSON n LENGTH "${lock}" sources)
string(JSON digest GET "${lock}" sources Local catalog)
file(SHA256 "${index}" actual)
if(NOT n EQUAL 1 OR NOT digest STREQUAL actual)
  message(FATAL_ERROR "Registry selection or provenance missing")
endif()
file(REMOVE_RECURSE "${root}")
