find_package(ShuttleNative 2 CONFIG REQUIRED COMPONENTS feature)
if(NOT TARGET fixture::workspace OR NOT ShuttleNative_feature_FOUND OR NOT ShuttleNative_VERSION STREQUAL "2")
  message(FATAL_ERROR "Installed package not visible")
endif()
