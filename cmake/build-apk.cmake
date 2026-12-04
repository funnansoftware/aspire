# Gradle owns the package, including SDL's Java activity and native libraries.
# The NDK CMake presets can invoke the same Android build. Gradle's own native
# build, from app/evford/android/CMakeLists.txt, gets none of this.
if(NOT ANDROID OR EVFORD_VCPKG_INSTALLED_DIR)
    return()
endif()

set(_evford_android_dir "${CMAKE_SOURCE_DIR}/app/evford/android")
if(CMAKE_HOST_WIN32)
    set(_evford_gradle "${_evford_android_dir}/gradlew.bat")
else()
    set(_evford_gradle "${_evford_android_dir}/gradlew")
endif()

add_custom_target(apk-debug
    COMMAND "${_evford_gradle}" -p "${_evford_android_dir}" assembleDebug
    WORKING_DIRECTORY "${_evford_android_dir}"
    COMMENT "Building the evford debug APK"
    USES_TERMINAL
    VERBATIM
)
add_custom_target(apk-release
    COMMAND "${_evford_gradle}" -p "${_evford_android_dir}" assembleRelease
    WORKING_DIRECTORY "${_evford_android_dir}"
    COMMENT "Building the unsigned evford release APK"
    USES_TERMINAL
    VERBATIM
)
add_custom_target(apk DEPENDS apk-debug apk-release)

# Installs the debug APK on the device or emulator adb is connected to, starts
# evford, and checks it keeps running. It's skipped when nothing is connected.
# The release APK is unsigned, so it can't be installed.
if(BUILD_TESTING)
    find_program(ADB_EXECUTABLE adb HINTS "$ENV{ANDROID_HOME}/platform-tools")
    add_test(NAME evford-apk-smoke
        COMMAND "${CMAKE_COMMAND}"
            "-DADB=${ADB_EXECUTABLE}"
            "-DAPK=${_evford_android_dir}/app/build/outputs/apk/debug/app-debug.apk"
            -DPACKAGE=org.aspire.evford
            -DACTIVITY=.EvfordActivity
            "-DOUTPUT_DIR=${CMAKE_BINARY_DIR}/evford-apk-smoke"
            -P "${CMAKE_SOURCE_DIR}/cmake/run-apk.cmake"
    )
    set_tests_properties(evford-apk-smoke PROPERTIES
        SKIP_RETURN_CODE 77
        TIMEOUT 300
    )
endif()
