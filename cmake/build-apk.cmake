# Gradle owns the package, including SDL's Java activity and native libraries.
# The NDK CMake presets can invoke the same Android build. Gradle's own native
# build, from app/evford/android/CMakeLists.txt, gets none of this.
if(NOT ANDROID OR EVFORD_VCPKG_INSTALLED_DIR)
    return()
endif()

set(_evford_android_dir "${CMAKE_SOURCE_DIR}/app/evford/android")
set(_evford_debug_apk "${_evford_android_dir}/app/build/outputs/apk/debug/app-debug.apk")
if(CMAKE_HOST_WIN32)
    set(_evford_gradle "${_evford_android_dir}/gradlew.bat")
else()
    set(_evford_gradle "${_evford_android_dir}/gradlew")
endif()

# Gradle runs at build time, with the environment of whatever runs the build.
# Give it the SDK and JDK that cmake/android-toolchain.cmake found instead, so a
# JAVA_HOME that's wrong or unset there can't break it, and the CMake that
# configured this build first on PATH, for the Android Gradle plugin to find.
get_filename_component(_evford_cmake_bin "${CMAKE_COMMAND}" DIRECTORY)
set(_evford_gradle_env "${CMAKE_COMMAND}" -E env)
if(NOT DEFINED ENV{JAVA_HOME})
    list(APPEND _evford_gradle_env --unset=JAVA_HOME)
endif()
list(APPEND _evford_gradle_env --modify "PATH=path_list_prepend:${_evford_cmake_bin}")
foreach(_evford_variable IN ITEMS ANDROID_HOME JAVA_HOME)
    if(DEFINED ENV{${_evford_variable}})
        list(APPEND _evford_gradle_env "${_evford_variable}=$ENV{${_evford_variable}}")
    endif()
endforeach()

add_custom_target(apk-debug
    COMMAND ${_evford_gradle_env} "${_evford_gradle}" -p "${_evford_android_dir}" assembleDebug
    WORKING_DIRECTORY "${_evford_android_dir}"
    COMMENT "Building the evford debug APK"
    USES_TERMINAL
    VERBATIM
)
add_custom_target(apk-release
    COMMAND ${_evford_gradle_env} "${_evford_gradle}" -p "${_evford_android_dir}" assembleRelease
    WORKING_DIRECTORY "${_evford_android_dir}"
    COMMENT "Building the unsigned evford release APK"
    USES_TERMINAL
    VERBATIM
)
add_custom_target(apk DEPENDS apk-debug apk-release)

find_program(ADB_EXECUTABLE adb HINTS "$ENV{ANDROID_HOME}/platform-tools")
set(_evford_run_apk
    "${CMAKE_COMMAND}"
    "-DADB=${ADB_EXECUTABLE}"
    "-DAPK=${_evford_debug_apk}"
    -DPACKAGE=org.aspire.evford
    -DACTIVITY=.EvfordActivity
)

# Builds the debug APK, installs it on the device or emulator adb is connected
# to, and starts evford there, as Android Studio's Run does.
add_custom_target(apk-run
    COMMAND ${_evford_run_apk} -DLAUNCH=ON -P "${CMAKE_SOURCE_DIR}/cmake/run-apk.cmake"
    COMMENT "Installing and starting evford"
    USES_TERMINAL
    VERBATIM
)
add_dependencies(apk-run apk-debug)

add_custom_target(evford-run-emulator
    COMMAND ${_evford_run_apk} -DLAUNCH=ON -DEMULATOR_ONLY=ON -P "${CMAKE_SOURCE_DIR}/cmake/run-apk.cmake"
    COMMENT "Installing and starting evford on a running Android emulator"
    USES_TERMINAL
    VERBATIM
)
add_dependencies(evford-run-emulator apk-debug)

# Installs the debug APK, starts evford, and checks it keeps running. It's
# skipped when nothing is connected. The release APK is unsigned, so it can't be
# installed.
if(BUILD_TESTING)
    add_test(NAME evford-apk-smoke
        COMMAND ${_evford_run_apk}
            "-DOUTPUT_DIR=${CMAKE_BINARY_DIR}/evford-apk-smoke"
            -P "${CMAKE_SOURCE_DIR}/cmake/run-apk.cmake"
    )
    set_tests_properties(evford-apk-smoke PROPERTIES
        SKIP_RETURN_CODE 77
        TIMEOUT 300
    )
endif()
