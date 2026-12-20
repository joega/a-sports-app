# Match Yakker's pinned encoder and decoder. Build with the cgo toolchain:
# Qt can use MSVC even though the Go helper requires GCC on Windows.
include(ExternalProject)
set(SPORTS_OPUS_ARCHIVE "https://downloads.xiph.org/releases/opus/opus-1.5.2.tar.gz"
    CACHE STRING "URL or local path to the verified Opus 1.5.2 source archive")
execute_process(COMMAND "${SPORTS_GO_EXECUTABLE}" env CC
    OUTPUT_VARIABLE cgo_cc OUTPUT_STRIP_TRAILING_WHITESPACE
    COMMAND_ERROR_IS_FATAL ANY)
set(opus_root "${CMAKE_CURRENT_BINARY_DIR}/native/opus")
if(POLICY CMP0135)
    cmake_policy(SET CMP0135 NEW)
endif()
if(WIN32)
    set(codec_generator Ninja)
else()
    set(codec_generator "Unix Makefiles")
endif()
ExternalProject_Add(sports_opus
    PREFIX "${opus_root}"
    URL "${SPORTS_OPUS_ARCHIVE}"
    URL_HASH SHA256=65c1d2f78b9f2fb20082c38cbe47c951ad5839345876e46941612ee87f9a7ce1
    TLS_VERIFY ON
    CONFIGURE_COMMAND "${CMAKE_COMMAND}" -S <SOURCE_DIR> -B <BINARY_DIR>
        -G "${codec_generator}" "-DCMAKE_C_COMPILER=${cgo_cc}"
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON
        -DCMAKE_C_FLAGS=-fno-math-errno -DCMAKE_INSTALL_PREFIX=<INSTALL_DIR>
        -DCMAKE_INSTALL_LIBDIR=lib -DBUILD_TESTING=OFF -DBUILD_SHARED_LIBS=OFF
        -DOPUS_INSTALL_PKG_CONFIG_MODULE=OFF
        -DOPUS_INSTALL_CMAKE_CONFIG_MODULE=OFF
    BUILD_COMMAND "${CMAKE_COMMAND}" --build <BINARY_DIR> --parallel 4
    INSTALL_COMMAND "${CMAKE_COMMAND}" --install <BINARY_DIR>
    LOG_CONFIGURE ON LOG_BUILD ON LOG_INSTALL ON LOG_OUTPUT_ON_FAILURE ON
)

# libopusenc 0.2.1 ships only autotools. Use its six library translation
# units with the same cgo compiler, even for MSVC Qt and Apple Silicon.
set(SPORTS_OPUSENC_ARCHIVE "https://downloads.xiph.org/releases/opus/libopusenc-0.2.1.tar.gz"
    CACHE STRING "URL or local path to the verified libopusenc 0.2.1 archive")
ExternalProject_Add(sports_opusenc
    DEPENDS sports_opus
    PREFIX "${CMAKE_CURRENT_BINARY_DIR}/native/opusenc"
    URL "${SPORTS_OPUSENC_ARCHIVE}"
    URL_HASH SHA256=8298db61a8d3d63e41c1a80705baa8ce9ff3f50452ea7ec1c19a564fe106cbb9
    TLS_VERIFY ON
    PATCH_COMMAND "${CMAKE_COMMAND}" -E copy_if_different
        "${CMAKE_CURRENT_LIST_DIR}/OpusEncoder.cmake" <SOURCE_DIR>/CMakeLists.txt
    CONFIGURE_COMMAND "${CMAKE_COMMAND}" -S <SOURCE_DIR> -B <BINARY_DIR>
        -G "${codec_generator}" "-DCMAKE_C_COMPILER=${cgo_cc}"
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON
        "-DCMAKE_INSTALL_PREFIX=${opus_root}"
    BUILD_COMMAND "${CMAKE_COMMAND}" --build <BINARY_DIR> --parallel 4
    INSTALL_COMMAND "${CMAKE_COMMAND}" --install <BINARY_DIR>
    LOG_CONFIGURE ON LOG_BUILD ON LOG_INSTALL ON LOG_OUTPUT_ON_FAILURE ON
)
