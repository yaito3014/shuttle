cmake_minimum_required(VERSION 3.24)
project(ShuttleRedirectFixture LANGUAGES NONE)

set(CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/prefix")

include("${fixture_case}.cmake")
