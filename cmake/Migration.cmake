target_sources(sports_core PRIVATE src/migration.cpp src/migration.h src/sportimport.cpp src/sportimport.h src/radioimport.cpp src/radioimport.h)
if(BUILD_TESTING)
    foreach(adapter sportimport radioimport)
        add_executable(${adapter}_tests tests/${adapter}.cpp)
        target_link_libraries(${adapter}_tests PRIVATE sports_core Qt6::Test)
        add_test(NAME ${adapter} COMMAND ${adapter}_tests)
    endforeach()
endif()
if(BUILD_TESTING AND SPORTS_BUILD_AUDIO AND Python3_Interpreter_FOUND)
    add_test(NAME migration COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/migration.py"
        "$<TARGET_FILE:a-sports-app>" "${SPORTS_AUDIO_HELPER}" "${CMAKE_CURRENT_SOURCE_DIR}/audio/ballpark.mp3")
    set_tests_properties(migration PROPERTIES TIMEOUT 150)
endif()
target_sources(sports_core PRIVATE src/importservice.cpp src/importservice.h)
if(BUILD_TESTING AND SPORTS_BUILD_AUDIO AND Python3_Interpreter_FOUND
   AND CMAKE_SYSTEM_NAME STREQUAL "Linux" AND TARGET Qt6::DBus AND SPORTS_DBUS_RUN_SESSION)
    find_program(SPORTS_GDBUS gdbus)
    if(SPORTS_GDBUS)
        add_test(NAME profile_switch COMMAND "${SPORTS_DBUS_RUN_SESSION}"
            "--config-file=${CMAKE_CURRENT_SOURCE_DIR}/tests/desktop-bus.conf"
            -- "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/switch_profile.py"
            "$<TARGET_FILE:a-sports-app>" "${SPORTS_GDBUS}")
        set_tests_properties(profile_switch PROPERTIES TIMEOUT 60)
    endif()
endif()
