add_library(codec INTERFACE)
add_library(example::codec ALIAS codec)

target_sources(
  codec
  INTERFACE FILE_SET example_codec_headers TYPE HEADERS BASE_DIRS ${CMAKE_CURRENT_SOURCE_DIR}/include FILES ${CMAKE_CURRENT_SOURCE_DIR}/include/codec.hpp
)
