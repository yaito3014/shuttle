function(shuttle_add_configure_test name fixture provider)
  add_test(
    NAME "shuttle.${name}"
    COMMAND
      "${CMAKE_COMMAND}" "-Dsource_dir=${CMAKE_CURRENT_SOURCE_DIR}/${fixture}" "-Dbinary_dir=${CMAKE_CURRENT_BINARY_DIR}/${name}" "-Dprovider=${provider}"
      ${ARGN} -P "${CMAKE_CURRENT_SOURCE_DIR}/RunConfigure.cmake"
  )
endfunction()

set(shuttle_provider "${PROJECT_SOURCE_DIR}/cmake/ShuttleProvider.cmake")

shuttle_add_configure_test(workspace workspace "${shuttle_provider}")
shuttle_add_configure_test(unmanaged unmanaged "${shuttle_provider}")
shuttle_add_configure_test(cycle cycle "${shuttle_provider}" "-Dexpected_error=Shuttle: dependency cycle involving CycleA")

set(redirect_provider "${CMAKE_CURRENT_SOURCE_DIR}/redirect/Provider.cmake")

shuttle_add_configure_test(redirect.requests redirect "${redirect_provider}" -Dfixture_case=Requests)
shuttle_add_configure_test(
  redirect.required_failure
  redirect
  "${redirect_provider}"
  -Dfixture_case=RequiredFailure
  "-Dexpected_error=RedirectFixture: missing required component"
)
shuttle_add_configure_test(redirect.version_fallback redirect "${redirect_provider}" -Dfixture_case=VersionFallback)
