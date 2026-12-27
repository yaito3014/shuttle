# These cases run under CTest with CMake alone. CI also checks the same
# documents against the published schemas with an external draft validator.
function(validate_document schema path success)
  if(NOT validator)
    return()
  endif()
  set(input "${path}")
  if(path MATCHES "[.]jsonc$")
    # check-jsonschema needs strict JSON. Preserve the editor hint for validation.
    file(READ "${path}" document)
    string(JSON normalized GET "${document}")
    set(input "${root}/normalized.json")
    file(WRITE "${input}" "${normalized}")
  endif()
  execute_process(
    COMMAND "${validator}" --schemafile "${repo}/schemas/${schema}.schema.json" "${input}"
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE log
    ERROR_VARIABLE errors
  )
  if((success AND NOT rc EQUAL 0) OR (NOT success AND NOT rc EQUAL 1))
    message(FATAL_ERROR "Schema validation of ${path} failed expectations (${rc}) ${log} ${errors}")
  endif()
endfunction()
