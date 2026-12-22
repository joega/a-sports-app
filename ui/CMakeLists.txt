# Qt scans the executable's source directory recursively when deploying QML.
# Start at the app UI so tests, optional integrations and in-tree SDKs cannot
# pull their own dependencies into the package.
qt_add_executable(a-sports-app ../src/main.cpp)
target_compile_definitions(a-sports-app PRIVATE SPORTS_VERSION="${PROJECT_VERSION}")
target_link_libraries(a-sports-app PRIVATE sports_core)
set_target_properties(a-sports-app PROPERTIES
    MACOSX_BUNDLE TRUE WIN32_EXECUTABLE TRUE
    RUNTIME_OUTPUT_DIRECTORY "${PROJECT_BINARY_DIR}")
if(WIN32)
    configure_file(../share/a-sports-app.rc.in a-sports-app.rc @ONLY)
    target_sources(a-sports-app PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/a-sports-app.rc")
elseif(APPLE)
    set(icon "${PROJECT_SOURCE_DIR}/share/a-sports-app.icns")
    set_source_files_properties("${icon}" PROPERTIES MACOSX_PACKAGE_LOCATION Resources)
    target_sources(a-sports-app PRIVATE "${icon}")
    set_target_properties(a-sports-app PROPERTIES
        MACOSX_BUNDLE_BUNDLE_NAME "A Sports App"
        MACOSX_BUNDLE_GUI_IDENTIFIER "io.github.joega.a-sports-app"
        MACOSX_BUNDLE_ICON_FILE "a-sports-app.icns"
        MACOSX_BUNDLE_BUNDLE_VERSION "${PROJECT_VERSION}"
        MACOSX_BUNDLE_SHORT_VERSION_STRING "${PROJECT_VERSION}")
endif()
file(GLOB score_views CONFIGURE_DEPENDS "${PROJECT_SOURCE_DIR}/scores/*.qml")
set_property(TARGET a-sports-app PROPERTY QT_QML_IMPORT_SCANNER_EXTRA_ARGS
    -qmlFiles ${score_views})

if(APPLE AND SPORTS_BUILD_AUDIO)
    # Keep the toolchain's bundle metadata and describe why the embedded
    # helper requests LAN access. Packaging signs the completed bundle.
    set(app_plist "$<TARGET_BUNDLE_DIR:a-sports-app>/Contents/Info.plist")
    add_custom_command(TARGET a-sports-app POST_BUILD
        COMMAND /usr/bin/plutil -replace NSLocalNetworkUsageDescription -string
            "Find AirPlay, Google Cast and Sonos speakers and play audio on the output you choose." "${app_plist}"
        COMMAND /usr/bin/plutil -replace NSBonjourServices -json "[\"_googlecast._tcp\",\"_sonos._tcp\",\"_raop._tcp\"]" "${app_plist}"
        VERBATIM)
endif()
