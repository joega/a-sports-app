target_sources(sports_core PRIVATE src/appupdater.cpp src/appupdater.h src/profile.cpp src/profile.h src/audio.cpp src/audio.h)
if(BUILD_TESTING)
    add_executable(updater_tests tests/updater.cpp)
    target_link_libraries(updater_tests PRIVATE sports_core Qt6::Test)
    add_test(NAME updater COMMAND updater_tests)
    set_tests_properties(updater PROPERTIES TIMEOUT 60)

    add_executable(profile_tests tests/profile.cpp)
    target_link_libraries(profile_tests PRIVATE sports_core Qt6::Test)
    add_test(NAME profile COMMAND profile_tests)

    add_executable(audio_tests tests/audio.cpp)
    target_link_libraries(audio_tests PRIVATE sports_core Qt6::Test)
    add_test(NAME audio_protocol COMMAND audio_tests)
    if(SPORTS_BUILD_AUDIO)
        find_package(Python3 COMPONENTS Interpreter)
        if(Python3_Interpreter_FOUND)
            if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
                add_test(NAME install_linux COMMAND "${Python3_EXECUTABLE}"
                    "${CMAKE_CURRENT_SOURCE_DIR}/tests/install_linux.py")
            endif()
            add_test(NAME native_archives COMMAND "${Python3_EXECUTABLE}"
                "${CMAKE_CURRENT_SOURCE_DIR}/tests/native_archives.py")
            add_test(NAME release_inventory COMMAND "${Python3_EXECUTABLE}"
                "${CMAKE_CURRENT_SOURCE_DIR}/tests/release_inventory.py")
            add_test(NAME recorder_recovery COMMAND "${Python3_EXECUTABLE}"
                "${CMAKE_CURRENT_SOURCE_DIR}/tests/recorder_recovery.py"
                "${SPORTS_AUDIO_HELPER}" "${CMAKE_CURRENT_SOURCE_DIR}/audio/ballpark.mp3"
                --ui "$<TARGET_FILE:live_audio_tests>")
            add_test(NAME dvr_smoke COMMAND "${Python3_EXECUTABLE}"
                "${CMAKE_CURRENT_SOURCE_DIR}/bin/soak-dvr" --helper "${SPORTS_AUDIO_HELPER}" --seconds 8)
            add_test(NAME dvr_disconnect COMMAND "${Python3_EXECUTABLE}"
                "${CMAKE_CURRENT_SOURCE_DIR}/bin/soak-dvr" --helper "${SPORTS_AUDIO_HELPER}" --seconds 18 --disconnect)
            set_tests_properties(recorder_recovery dvr_smoke dvr_disconnect PROPERTIES TIMEOUT 75)
            if(WIN32)
                # Avoid competing with the Go build for the loopback stream's clock.
                set_tests_properties(dvr_smoke dvr_disconnect PROPERTIES RUN_SERIAL TRUE)
            endif()
        endif()

        add_executable(sample_tests tests/sample.cpp)
        target_link_libraries(sample_tests PRIVATE sports_core Qt6::Test Qt6::QuickTest)
        add_dependencies(sample_tests sports_audio)
        add_test(NAME sample_ui COMMAND sample_tests)
        set_tests_properties(sample_ui PROPERTIES TIMEOUT 45
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;SPORTS_TEST_HELPER=${SPORTS_AUDIO_HELPER}")
        add_test(NAME audio_smoke COMMAND a-sports-app --mode sample --null-output --audio-smoke-test)
        set_tests_properties(audio_smoke PROPERTIES TIMEOUT 30
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")

        add_executable(live_audio_tests tests/live_audio.cpp tests/TestDesktop.h)
        target_link_libraries(live_audio_tests PRIVATE sports_core Qt6::Test Qt6::QuickTest Qt6::Network)
        add_dependencies(live_audio_tests a-sports-app audio_tests)
        add_test(NAME live_audio COMMAND live_audio_tests)
        if(WIN32 OR (APPLE AND CMAKE_SYSTEM_PROCESSOR STREQUAL "x86_64"))
            # The fixture pumps real-time radio alongside software-rendered UI.
            set_tests_properties(live_audio PROPERTIES RUN_SERIAL TRUE)
        endif()
        # The complete playback and DVR suite takes up to two minutes on Intel Macs.
        set_tests_properties(live_audio PROPERTIES TIMEOUT 180
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;SPORTS_TEST_HELPER=${SPORTS_AUDIO_HELPER};SPORTS_TEST_APP=$<TARGET_FILE:a-sports-app>;SPORTS_FAKE_AUDIO=$<TARGET_FILE:audio_tests>")
    endif()

    add_executable(live_score_tests tests/live_scores.cpp tests/TestDesktop.h)
    target_link_libraries(live_score_tests PRIVATE sports_core Qt6::Test Qt6::QuickTest)
    add_test(NAME live_scores COMMAND live_score_tests)
    # This is the budget for the entire software-rendered suite. Each UI
    # interaction still has its own much shorter Qt Test deadline.
    set_tests_properties(live_scores PROPERTIES TIMEOUT 120
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
    if(APPLE AND CMAKE_SYSTEM_PROCESSOR STREQUAL "x86_64")
        # Intel hosted runners can spend over two minutes rendering this
        # suite. Match live_audio without relaxing individual Qt waits.
        set_tests_properties(live_scores PROPERTIES TIMEOUT 180)
    endif()
endif()
