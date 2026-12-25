# Keep the original PNGs in Git. Only one representation of each image is
# embedded, under an extensionless ID so Qt detects the codec from its bytes.
set(SPORTS_SCENE_FORMAT "jpeg" CACHE STRING "Background codec (jpeg, webp or png)")
set_property(CACHE SPORTS_SCENE_FORMAT PROPERTY STRINGS jpeg webp png)
if(NOT SPORTS_SCENE_FORMAT MATCHES "^(jpeg|webp|png)$")
    message(FATAL_ERROR "SPORTS_SCENE_FORMAT must be jpeg, webp or png")
endif()
option(SPORTS_PACK_LOGOS "Pack team marks as lossless WebP where smaller" ON)
add_executable(pack_artwork EXCLUDE_FROM_ALL tools/pack-artwork.cpp)
target_link_libraries(pack_artwork PRIVATE Qt6::Gui)

file(GLOB masters RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}" CONFIGURE_DEPENDS
    assets/teams/*.png assets/scenes/*.png)
list(REMOVE_ITEM content ${masters})
set(art)
file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/packed/logo/assets/teams"
                    "${CMAKE_CURRENT_BINARY_DIR}/packed/${SPORTS_SCENE_FORMAT}/assets/scenes")
foreach(master IN LISTS masters)
    string(REGEX REPLACE "\\.png$" "" id "${master}")
    set(codec png)
    if(id MATCHES "^assets/teams/")
        if(SPORTS_PACK_LOGOS)
            set(codec logo)
        endif()
    elseif(NOT id MATCHES "/(arena|boston|fenway)$")
        # Keep all four original demo captures pixel-identical.
        set(codec "${SPORTS_SCENE_FORMAT}")
    endif()
    set(image "${master}")
    if(NOT codec STREQUAL "png")
        set(image "${CMAKE_CURRENT_BINARY_DIR}/packed/${codec}/${id}")
        add_custom_command(OUTPUT "${image}"
            COMMAND pack_artwork "${codec}" "${CMAKE_CURRENT_SOURCE_DIR}/${master}" "${image}"
            DEPENDS pack_artwork "${master}"
            VERBATIM)
    endif()
    set_source_files_properties("${image}" PROPERTIES QT_RESOURCE_ALIAS "${id}")
    list(APPEND art "${image}")
endforeach()

# Qt may decode a full WebP before scaling it down for the station list.
# Keep the originals available for large windows and high-DPI displays.
file(GLOB station_images RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}" CONFIGURE_DEPENDS
    assets/stations/*.webp)
file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/packed/stations")
foreach(master IN LISTS station_images)
    get_filename_component(name "${master}" NAME_WLE)
    set(image "${CMAKE_CURRENT_BINARY_DIR}/packed/stations/${name}.png")
    add_custom_command(OUTPUT "${image}"
        COMMAND pack_artwork station "${CMAKE_CURRENT_SOURCE_DIR}/${master}" "${image}"
        DEPENDS pack_artwork "${master}"
        VERBATIM)
    set_source_files_properties("${image}" PROPERTIES QT_RESOURCE_ALIAS "previews/${name}.png")
    list(APPEND art "${image}")
endforeach()

# Embed large images directly in object files instead of compiling generated C++.
qt_add_resources(sports_core "artwork" BIG_RESOURCES PREFIX "/" FILES ${art} OPTIONS -no-compress)
