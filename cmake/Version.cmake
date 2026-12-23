# Project and updater versions stay numeric. Optimized builds are still
# development snapshots unless the packager explicitly selects this version.
function(sports_build_identity)
    if(NOT "${SPORTS_RELEASE_VERSION}" STREQUAL "" AND
       NOT "${SPORTS_RELEASE_VERSION}" STREQUAL "${PROJECT_VERSION}")
        message(FATAL_ERROR "SPORTS_RELEASE_VERSION must match ${PROJECT_VERSION}")
    endif()
    set(revision "${SPORTS_SOURCE_REVISION}")
    if(EXISTS "${source}/.git")
        find_program(git_program git)
        if(git_program)
            execute_process(COMMAND "${git_program}" -C "${source}" rev-parse --verify HEAD
                RESULT_VARIABLE status OUTPUT_VARIABLE head OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
            if(status EQUAL 0)
                if(NOT "${revision}" STREQUAL "" AND NOT "${revision}" STREQUAL "${head}")
                    message(FATAL_ERROR "SPORTS_SOURCE_REVISION differs from HEAD")
                endif()
                set(revision "${head}")
            endif()
        endif()
    endif()
    if("${revision}" STREQUAL "")
        if(NOT "${SPORTS_RELEASE_VERSION}" STREQUAL "")
            message(FATAL_ERROR "Release builds require Git HEAD or SPORTS_SOURCE_REVISION")
        endif()
        set(short unknown)
    else()
        string(LENGTH "${revision}" length)
        if(NOT revision MATCHES "^[0-9a-f]+$" OR NOT (length EQUAL 40 OR length EQUAL 64))
            message(FATAL_ERROR "SPORTS_SOURCE_REVISION must be a full lowercase Git commit ID")
        endif()
        string(SUBSTRING "${revision}" 0 12 short)
    endif()
    set(display "${PROJECT_VERSION}")
    if("${SPORTS_RELEASE_VERSION}" STREQUAL "")
        string(APPEND display "-dev")
    endif()
    set(identity "${display} (revision ${short})")
    file(CONFIGURE OUTPUT "${output}/sports_build.h" CONTENT [=[
#pragma once
#define SPORTS_DISPLAY_VERSION "@display@"
#define SPORTS_REVISION "@short@"
#define SPORTS_BUILD_ID "@identity@"
]=] @ONLY)
    file(CONFIGURE OUTPUT "${output}/build.txt" CONTENT "a-sports-app @identity@\n" @ONLY)
endfunction()

if(CMAKE_SCRIPT_MODE_FILE)
    sports_build_identity()
    return()
endif()

set(SPORTS_RELEASE_VERSION "" CACHE STRING "Exact project version for a release build (empty for development)")
set(SPORTS_SOURCE_REVISION "" CACHE STRING "Full Git commit ID for an exported source tree")
set(source "${PROJECT_SOURCE_DIR}")
set(output "${PROJECT_BINARY_DIR}/identity")
sports_build_identity()
# Refresh HEAD even on incremental builds. file(CONFIGURE) leaves unchanged
# headers untouched, so a second build at the same revision needs no relink.
add_custom_target(sports_identity
    COMMAND "${CMAKE_COMMAND}" "-Dsource=${source}" "-Doutput=${output}"
        "-DPROJECT_VERSION=${PROJECT_VERSION}" "-DSPORTS_RELEASE_VERSION=${SPORTS_RELEASE_VERSION}"
        "-DSPORTS_SOURCE_REVISION=${SPORTS_SOURCE_REVISION}" -P "${CMAKE_CURRENT_LIST_FILE}"
    BYPRODUCTS "${output}/sports_build.h" "${output}/build.txt" VERBATIM)
foreach(target a-sports-app sports_core sports_desktop)
    add_dependencies(${target} sports_identity)
    target_include_directories(${target} PRIVATE "${output}")
endforeach()
if(APPLE)
    set(build_info_dir "a-sports-app.app/Contents/Resources")
else()
    set(build_info_dir "${CMAKE_INSTALL_DATADIR}/a-sports-app")
endif()
install(FILES "${output}/build.txt" CHANGELOG.md DESTINATION "${build_info_dir}")
if(BUILD_TESTING)
    add_test(NAME build_identity COMMAND "${CMAKE_COMMAND}"
        "-Dapp=$<TARGET_FILE:a-sports-app>" "-Didentity=${output}/build.txt"
        "-Dversion=${PROJECT_VERSION}" -P "${CMAKE_CURRENT_LIST_DIR}/VersionTests.cmake")
endif()
