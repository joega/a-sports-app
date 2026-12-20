# LayerShellQt uses a compositor plugin from the host's Qt installation.
# Portable bundles retain the movable window without a system Qt dependency.
if(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND NOT SPORTS_DEPLOY_QT)
    find_package(LayerShellQt 6.6 QUIET)
    find_package(PkgConfig QUIET)
    if(TARGET LayerShellQt::Interface AND PkgConfig_FOUND)
        pkg_check_modules(WaylandClient QUIET IMPORTED_TARGET wayland-client)
        if(TARGET PkgConfig::WaylandClient)
            target_sources(sports_core PRIVATE src/tickerplacement.h)
            target_compile_definitions(sports_core PRIVATE SPORTS_LAYER_SHELL)
            target_link_libraries(sports_core PRIVATE LayerShellQt::Interface PkgConfig::WaylandClient)
        endif()
    endif()
endif()
