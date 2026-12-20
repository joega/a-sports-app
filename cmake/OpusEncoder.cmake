cmake_minimum_required(VERSION 3.21)
project(opusenc VERSION 0.2.1 LANGUAGES C)
add_library(opusenc STATIC
    src/ogg_packer.c src/opus_header.c src/opusenc.c
    src/picture.c src/resample.c src/unicode_support.c)
target_include_directories(opusenc PRIVATE include "${CMAKE_INSTALL_PREFIX}/include/opus")
target_compile_definitions(opusenc PRIVATE
    OPE_BUILD OP_HAVE_LRINTF RESAMPLE_FULL_SINC_TABLE
    OUTSIDE_SPEEX RANDOM_PREFIX=libopusenc
    PACKAGE_NAME="libopusenc" PACKAGE_VERSION="${PROJECT_VERSION}")
install(TARGETS opusenc ARCHIVE DESTINATION lib)
install(FILES include/opusenc.h DESTINATION include/opus)
