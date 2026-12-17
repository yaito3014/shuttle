cmake_minimum_required(VERSION 3.24)
find_package(Git REQUIRED)
string(RANDOM nonce)
set(root "${CMAKE_CURRENT_BINARY_DIR}/git refs ${nonce}")
set(upstream "${root}/repo")
set(src "${CMAKE_CURRENT_LIST_DIR}")
set(workspace "${root}/workspace.json")
set(lock "${root}/workspace.lock.json")
set(tool "${repo}/cmake/ShuttleTool.cmake")
set(common "${CMAKE_COMMAND}" "-DSHUTTLE_WORKSPACE=${root}" "-DSHUTTLE_CACHE_DIR=${root}/cache")
set(configure ${common} -S "${src}" "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${provider}")
file(MAKE_DIRECTORY "${upstream}")
configure_file("${src}/workspace.json.in" "${workspace}" @ONLY)

function(run_git)
  execute_process(
    COMMAND "${GIT_EXECUTABLE}" -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false -c tag.gpgSign=false ${ARGN}
    WORKING_DIRECTORY "${upstream}"
    OUTPUT_VARIABLE output
    OUTPUT_STRIP_TRAILING_WHITESPACE
    COMMAND_ERROR_IS_FATAL ANY
  )
  set(result "${output}" PARENT_SCOPE)
endfunction()

function(commit marker)
  file(
    WRITE "${upstream}/CMakeLists.txt"
    "add_library(Branch::Branch INTERFACE IMPORTED GLOBAL)\nset_property(TARGET Branch::Branch PROPERTY REVISION_MARKER ${marker})\n"
  )
  run_git(add CMakeLists.txt)
  run_git(commit -qm "${marker}")
  run_git(rev-parse HEAD)
  set(${marker} "${result}" PARENT_SCOPE)
endfunction()

function(check_pin path package ref expected)
  file(READ "${path}" document)
  string(JSON record GET "${document}" sources "${package}")
  string(JSON actual GET "${record}" pin)
  string(JSON requested GET "${record}" ref)
  if(NOT actual STREQUAL expected OR NOT requested STREQUAL ref)
    message(FATAL_ERROR "Expected ${ref} at ${expected}, got ${record}")
  endif()
endfunction()

function(git_refs_action name)
  execute_process(
    COMMAND ${common} "-DSHUTTLE_ACTION=${name}" ${ARGN} -P "${tool}"
    COMMAND_ERROR_IS_FATAL ANY
  )
endfunction()

function(build dir marker)
  execute_process(
    COMMAND ${configure} -B "${root}/${dir}" "-Dexpected=${marker}" ${ARGN}
    COMMAND_ERROR_IS_FATAL ANY
  )
  check_pin("${root}/${dir}/selected.json" Branch refs/heads/release/stable "${${marker}}")
endfunction()

function(expect_ref_error reason)
  execute_process(COMMAND ${ARGN} RESULT_VARIABLE rc ERROR_VARIABLE error OUTPUT_QUIET)
  string(REGEX REPLACE "[ \r\n\t]+" " " error "${error}")
  if(rc EQUAL 0 OR NOT error MATCHES "${reason}")
    message(FATAL_ERROR "Expected ${reason}, got ${error}")
  endif()
endfunction()

# Inspect without Git even when no lock or upstream exists.
execute_process(
  COMMAND ${common} -DSHUTTLE_ACTION=PLAN -DCMAKE_DISABLE_FIND_PACKAGE_Git=TRUE -P "${tool}"
  ERROR_VARIABLE plan
  COMMAND_ERROR_IS_FATAL ANY
)
string(JSON ref GET "${plan}" packages Branch ref)
if(NOT ref STREQUAL "refs/heads/release/stable" OR EXISTS "${lock}")
  message(FATAL_ERROR "Unexpected Git plan ${plan}")
endif()
run_git(init -q)
run_git(symbolic-ref HEAD refs/heads/release/stable)
commit(first)
run_git(
  tag
  -a
  release/stable
  -m
  annotated
)
run_git(tag v1-NOTFOUND)

run_git(rev-parse HEAD:CMakeLists.txt)
run_git(tag blob "${result}")
file(READ "${workspace}" manifest)
string(REPLACE "v1-NOTFOUND" "blob" invalid "${manifest}")
file(WRITE "${workspace}" "${invalid}")
expect_ref_error("does not point to a commit" ${common} -DSHUTTLE_ACTION=CREATE -P "${tool}")
run_git(tag refs/heads/missing)
string(REPLACE "\"branch\": \"release/stable\"" "\"branch\": \"missing\"" invalid "${manifest}")
file(WRITE "${workspace}" "${invalid}")
expect_ref_error("cannot resolve refs/heads/missing" ${common} -DSHUTTLE_ACTION=CREATE -P "${tool}")
string(REPLACE "${upstream}" "./repo" invalid "${manifest}")
file(WRITE "${workspace}" "${invalid}")
expect_ref_error("absolute Git repository path" ${common} -DSHUTTLE_ACTION=CREATE -P "${tool}")
file(WRITE "${workspace}" "${manifest}")
file(WRITE "${root}/malformed.json" "{")
expect_ref_error(
  "invalid source lock"
  ${common}
  "-DSHUTTLE_SOURCE_LOCK=${root}/malformed.json"
  -DSHUTTLE_ACTION=UPDATE
  -P
  "${tool}"
)

set(ENV{CI} true)
expect_ref_error("LOCKED mode" ${configure} -B "${root}/ci")
unset(ENV{CI})
expect_ref_error("cannot resolve" ${configure} -B "${root}/cold" -DSHUTTLE_OFFLINE=ON)
expect_ref_error("cannot resolve" ${configure} -B "${root}/readonly" -DSHUTTLE_CACHE_READ_ONLY=ON)
expect_ref_error("cannot resolve" ${configure} -B "${root}/mirror" "-DSHUTTLE_MIRROR=${root}/mirror")
expect_ref_error("invalid SHUTTLE_GIT_REF_POLICY" ${configure} -B "${root}/bad" -DSHUTTLE_GIT_REF_POLICY=UNKNOWN)
set(ENV{GIT_DIR} "${root}/unrelated")
set(ENV{GIT_OBJECT_DIRECTORY} "${root}/unrelated/objects")
build(auto first -Dimperative=ON "-Dupstream=${upstream}")
unset(ENV{GIT_DIR})
unset(ENV{GIT_OBJECT_DIRECTORY})
if(EXISTS "${root}/unrelated")
  message(FATAL_ERROR "Git probe modified an unrelated repository")
endif()
check_pin("${root}/auto/selected.json" Direct refs/tags/release/stable "${first}")
build(float first -DSHUTTLE_GIT_REF_POLICY=FLOATING)
set(graph "-DSHUTTLE_GRAPH_LOCK=${root}/graph.json")
build(graph first "${graph}" -DSHUTTLE_GRAPH_ACTION=CREATE)
if(EXISTS "${lock}" OR NOT EXISTS "${root}/auto/_shuttle/git-refs.json")
  message(FATAL_ERROR "Implicit resolution must only write build-local pins")
endif()
set(custom "-DSHUTTLE_SOURCE_LOCK=${root}/custom.lock.json")
git_refs_action(CREATE "${custom}")
check_pin("${root}/custom.lock.json" Annotated refs/tags/release/stable "${first}")
check_pin("${root}/custom.lock.json" Light refs/tags/v1-NOTFOUND "${first}")

commit(second)
set(ENV{CI} true)
expect_ref_error("LOCKED mode" ${configure} -B "${root}/auto")
unset(ENV{CI})
build(auto first)
build(float first -DSHUTTLE_OFFLINE=ON -DCMAKE_DISABLE_FIND_PACKAGE_Git=TRUE)
build(float second -DSHUTTLE_OFFLINE=OFF -DCMAKE_DISABLE_FIND_PACKAGE_Git=FALSE)
build(replay first "${graph}" -DSHUTTLE_GIT_REF_POLICY=LOCKED -DSHUTTLE_OFFLINE=ON)
git_refs_action(VERIFY "${custom}")
git_refs_action(CREATE)
if(validator)
  execute_process(COMMAND "${validator}" --schemafile "${repo}/schemas/workspace-v2.schema.json" "${workspace}" COMMAND_ERROR_IS_FATAL ANY)
  execute_process(COMMAND "${validator}" --schemafile "${repo}/schemas/lock-v1.schema.json" "${lock}" COMMAND_ERROR_IS_FATAL ANY)
  execute_process(COMMAND "${validator}" --schemafile "${repo}/schemas/graph-v1.schema.json" "${root}/graph.json" COMMAND_ERROR_IS_FATAL ANY)
endif()
check_pin("${lock}" Branch refs/heads/release/stable "${second}")
check_pin("${lock}" Annotated refs/tags/release/stable "${first}")
build(locked second -DSHUTTLE_GIT_REF_POLICY=LOCKED)
build(locked second -DSHUTTLE_GIT_REF_POLICY=FLOATING -DCMAKE_DISABLE_FIND_PACKAGE_Git=TRUE)
build(custom first "${custom}")
build(auto second -Dimperative=OFF)
git_refs_action(PREFETCH)

# Verification and cache reuse must never follow a moved ref or depend on Git.
run_git(tag -f release/stable)
file(SHA256 "${lock}" before)
expect_ref_error("moved tag" ${common} -DSHUTTLE_ACTION=UPDATE -P "${tool}")
string(REPLACE "Annotated" "Renamed" renamed "${manifest}")
file(WRITE "${workspace}" "${renamed}")
expect_ref_error("moved tag" ${common} -DSHUTTLE_ACTION=UPDATE -P "${tool}")
file(WRITE "${workspace}" "${manifest}")
file(SHA256 "${lock}" after)
if(NOT before STREQUAL after)
  message(FATAL_ERROR "Rejected update changed the lock")
endif()
git_refs_action(VERIFY -DCMAKE_DISABLE_FIND_PACKAGE_Git=TRUE)
git_refs_action(UPDATE -DSHUTTLE_ACCEPT_MOVED_TAGS=ON)
check_pin("${lock}" Annotated refs/tags/release/stable "${second}")
expect_ref_error(
  "moved tag"
  ${configure}
  -B
  "${root}/update"
  "${graph}"
  -DSHUTTLE_GRAPH_ACTION=UPDATE
)
file(RENAME "${lock}" "${root}/saved.json")
expect_ref_error(
  "moved tag"
  ${configure}
  -B
  "${root}/update-live"
  "${graph}"
  -DSHUTTLE_GRAPH_ACTION=UPDATE
)
build(update-live second "${graph}" -DSHUTTLE_GRAPH_ACTION=UPDATE -DSHUTTLE_ACCEPT_MOVED_TAGS=ON)
build(float second -DSHUTTLE_ACCEPT_MOVED_TAGS=ON)
run_git(tag -f release/stable "${first}")
expect_ref_error("moved tag" ${configure} -B "${root}/float")
run_git(tag -f release/stable "${second}")
file(RENAME "${root}/saved.json" "${lock}")
commit(third)
git_refs_action(UPDATE)
check_pin("${lock}" Branch refs/heads/release/stable "${third}")
git_refs_action(PREFETCH)
file(
  WRITE "${workspace}"
  "{\"schema_version\":2,\"dependencies\":{\"Branch\":{\"candidates\":[{\"kind\":\"git\",\"repository\":\"${upstream}\",\"revision\":\"${first}\",\"version\":\"1\"}]}}}"
)
expect_ref_error("stale source Branch changed pin" ${configure} -B "${root}/fixed")
file(WRITE "${workspace}" "${manifest}")
file(RENAME "${upstream}" "${root}/unavailable")
git_refs_action(VERIFY_CACHE -DCMAKE_DISABLE_FIND_PACKAGE_Git=TRUE)
build(offline third -DSHUTTLE_OFFLINE=ON -DCMAKE_DISABLE_FIND_PACKAGE_Git=TRUE)
expect_ref_error("cannot resolve" ${common} -DSHUTTLE_ACTION=UPDATE -P "${tool}")

file(READ "${workspace}" manifest)
string(REPLACE "release/stable" "different" manifest "${manifest}")
file(WRITE "${workspace}" "${manifest}")
expect_ref_error("stale locked Git ref" ${common} -DSHUTTLE_ACTION=VERIFY -P "${tool}")
expect_ref_error("stale locked Git ref" ${configure} -B "${root}/stale")
file(REMOVE_RECURSE "${root}")
