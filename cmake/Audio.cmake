# The Qt process resolves its private helper relative to the executable. Build
# for the same native host, including inside Contents/MacOS for a Mac bundle.
find_program(SPORTS_GO_EXECUTABLE go REQUIRED)
set(audio_name "a-sports-audio${CMAKE_EXECUTABLE_SUFFIX}")
set(SPORTS_AUDIO_HELPER "$<TARGET_FILE_DIR:a-sports-app>/${audio_name}")
set(audio_dir "${CMAKE_CURRENT_SOURCE_DIR}/audio")
include("${CMAKE_CURRENT_LIST_DIR}/Opus.cmake")
set(go_command "${CMAKE_COMMAND}" -E env CGO_ENABLED=1 GOWORK=off
    "CGO_CFLAGS=-O2 -g \"-I${opus_root}/include/opus\""
    "CGO_LDFLAGS=\"-L${opus_root}/lib\"" "${SPORTS_GO_EXECUTABLE}")

# Let Go track source, embedded fixture, module and cgo dependencies in its
# incremental cache. Rebuild a missing helper even if Qt needs no relink.
add_custom_target(sports_audio
    COMMAND "${CMAKE_COMMAND}" -E make_directory "$<TARGET_FILE_DIR:a-sports-app>"
    COMMAND ${go_command} build -mod=readonly -trimpath -buildvcs=false -o "${SPORTS_AUDIO_HELPER}" .
    WORKING_DIRECTORY "${audio_dir}"
    COMMENT "Building the local audio helper"
    VERBATIM
)
add_dependencies(sports_audio sports_opusenc)
add_dependencies(a-sports-app sports_audio)

# install(TARGETS ... BUNDLE) already copies the complete Mac app directory.
if(NOT APPLE)
    install(PROGRAMS "${SPORTS_AUDIO_HELPER}" DESTINATION "${CMAKE_INSTALL_BINDIR}")
endif()
if(BUILD_TESTING)
    add_test(NAME audio_go COMMAND ${go_command} test -mod=readonly ./...)
    set_tests_properties(audio_go PROPERTIES WORKING_DIRECTORY "${audio_dir}" TIMEOUT 180)
endif()
