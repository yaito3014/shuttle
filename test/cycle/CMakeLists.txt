cmake_minimum_required(VERSION 3.24)
project(ShuttleCycleFixture LANGUAGES NONE)

shuttle_register_source(CycleA a fixture::cycle_a)
shuttle_register_source(CycleB b fixture::cycle_b)

find_package(CycleA CONFIG REQUIRED)
