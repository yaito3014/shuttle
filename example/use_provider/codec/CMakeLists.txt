cmake_minimum_required(VERSION 3.24)
project(codec VERSION 1.0 LANGUAGES CXX)
include(CMakePackageConfigHelpers)
include(GNUInstallDirs)

set(generated "${CMAKE_CURRENT_BINARY_DIR}/include/codec/version.hpp")
add_custom_command(
  OUTPUT "${generated}"
  COMMAND "${CMAKE_COMMAND}" "-Dversion=${PROJECT_VERSION_MAJOR}" "-Doutput=${generated}" -P "${CMAKE_CURRENT_SOURCE_DIR}/Generate.cmake"
  DEPENDS Generate.cmake CMakeLists.txt
  VERBATIM
)
add_custom_target(codec_generate DEPENDS "${generated}")

add_library(codec_headers INTERFACE)
add_library(example::codec::headers ALIAS codec_headers)
set_target_properties(codec_headers PROPERTIES EXPORT_NAME codec::headers)
add_dependencies(codec_headers codec_generate)
target_sources(codec_headers INTERFACE FILE_SET HEADERS BASE_DIRS include "${CMAKE_CURRENT_BINARY_DIR}/include" FILES include/codec.hpp "${generated}")

add_library(codec_core codec.cpp)
add_library(example::codec::core ALIAS codec_core)
set_target_properties(codec_core PROPERTIES EXPORT_NAME codec::core WINDOWS_EXPORT_ALL_SYMBOLS ON)
target_link_libraries(codec_core PUBLIC example::codec::headers)

add_library(codec INTERFACE)
add_library(example::codec ALIAS codec)
target_link_libraries(codec INTERFACE example::codec::core)

set(destination "${CMAKE_INSTALL_LIBDIR}/cmake/codec")
install(TARGETS codec codec_core codec_headers EXPORT codecTargets FILE_SET HEADERS)
install(EXPORT codecTargets NAMESPACE example:: DESTINATION "${destination}")
configure_package_config_file(codecConfig.cmake.in "${CMAKE_CURRENT_BINARY_DIR}/codecConfig.cmake" INSTALL_DESTINATION "${destination}")
write_basic_package_version_file("${CMAKE_CURRENT_BINARY_DIR}/codecConfigVersion.cmake" COMPATIBILITY SameMajorVersion)
install(FILES "${CMAKE_CURRENT_BINARY_DIR}/codecConfig.cmake" "${CMAKE_CURRENT_BINARY_DIR}/codecConfigVersion.cmake" DESTINATION "${destination}")
