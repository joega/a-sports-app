if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    find_package(Python3 COMPONENTS Interpreter)
    if(Python3_Interpreter_FOUND)
        add_test(NAME login_recorder COMMAND "${Python3_EXECUTABLE}" -B
            "${CMAKE_CURRENT_SOURCE_DIR}/tests/login_recorder.py"
            "${SPORTS_AUDIO_HELPER}" "${CMAKE_CURRENT_SOURCE_DIR}/audio/ballpark.mp3")
        set_tests_properties(login_recorder PROPERTIES TIMEOUT 60)
    endif()
endif()
