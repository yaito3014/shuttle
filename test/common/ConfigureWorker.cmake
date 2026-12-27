cmake_minimum_required(VERSION 3.24)
# Keep the configure output out of the pipeline connecting the two workers.
execute_process(COMMAND ${configure} -B "${build}" OUTPUT_VARIABLE log ERROR_VARIABLE log RESULT_VARIABLE result)
if(NOT result EQUAL 0)
  message(FATAL_ERROR "${log}")
endif()
