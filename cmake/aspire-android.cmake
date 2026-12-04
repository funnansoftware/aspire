include_guard(GLOBAL)

# Android packaging for aspire_add_executable, in cmake/aspire-executable.cmake. Gradle owns each app's package,
# including SDL's Java activity and the native libraries, which it builds itself for every ABI through
# cmake/android/CMakeLists.txt. The CMake build that the presets configure generates a Gradle project for each app from
# the templates in cmake/android/project, and adds targets that run Gradle on it, install the APK and test it.

# Quotes a value for a single-quoted Groovy string.
function(_aspire_android_groovy out value)
    string(REPLACE "\\" "\\\\" value "${value}")
    string(REPLACE "'" "\\'" value "${value}")
    set(${out} "${value}" PARENT_SCOPE)
endfunction()

# Escapes a value for an XML attribute.
function(_aspire_android_xml out value)
    string(REPLACE "&" "&amp;" value "${value}")
    string(REPLACE "<" "&lt;" value "${value}")
    string(REPLACE ">" "&gt;" value "${value}")
    string(REPLACE "\"" "&quot;" value "${value}")
    set(${out} "${value}" PARENT_SCOPE)
endfunction()

# Generates the Gradle project that packages <target>'s library, and adds its APK targets and smoke test. An empty
# package, label, version code or version name takes its default, as aspire_add_executable describes.
function(_aspire_android_add_package target package label version_code version_name)
    # The SDK platform and build tools the projects compile against. Keep them aligned with ANDROID_PLATFORM and
    # ANDROID_BUILD_TOOLS in .devcontainer/android/Dockerfile.
    set(_compile_sdk 36)
    set(_build_tools 36.0.0)

    # Gradle builds with the NDK this build uses, which cmake/android-toolchain.cmake chose, and for the same minimum
    # API level.
    set(_ndk_version "")
    if(EXISTS "${CMAKE_ANDROID_NDK}/source.properties")
        file(STRINGS "${CMAKE_ANDROID_NDK}/source.properties" _ndk_version REGEX "^Pkg\\.Revision *=")
        string(REGEX REPLACE "^Pkg\\.Revision *= *" "" _ndk_version "${_ndk_version}")
        string(STRIP "${_ndk_version}" _ndk_version)
    endif()
    if(NOT _ndk_version)
        message(FATAL_ERROR "aspire_add_executable: can't find the version of the NDK in \"${CMAKE_ANDROID_NDK}\".")
    endif()
    # The NDK's toolchain sets ANDROID_PLATFORM_LEVEL from ANDROID_PLATFORM. CMAKE_SYSTEM_VERSION isn't the level here.
    if(NOT ANDROID_PLATFORM_LEVEL MATCHES "^[0-9]+$")
        message(FATAL_ERROR "aspire_add_executable: the NDK's toolchain didn't set the API level, ANDROID_PLATFORM_LEVEL.")
    endif()

    # org.aspire.srd_lite for srd-lite: an application ID's segments are letters, digits and underscores, starting with
    # a letter.
    if(package STREQUAL "")
        string(TOLOWER "${target}" package)
        string(MAKE_C_IDENTIFIER "${package}" package)
        set(package "org.aspire.${package}")
    endif()
    if(NOT package MATCHES "^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)+$")
        message(FATAL_ERROR "aspire_add_executable: \"${package}\" isn't an Android application ID for ${target}. Pass "
                            "one, such as org.aspire.example, with ANDROID_PACKAGE.")
    endif()

    # "Srd Lite" for srd-lite.
    if(label STREQUAL "")
        string(REGEX MATCHALL "[^-_. ]+" _words "${target}")
        set(label "")
        foreach(_word IN LISTS _words)
            string(SUBSTRING "${_word}" 0 1 _first)
            string(SUBSTRING "${_word}" 1 -1 _rest)
            string(TOUPPER "${_first}" _first)
            list(APPEND label "${_first}${_rest}")
        endforeach()
        list(JOIN label " " label)
    endif()

    if(version_code STREQUAL "")
        set(version_code 1)
    endif()
    if(NOT version_code MATCHES "^[1-9][0-9]*$")
        message(FATAL_ERROR "aspire_add_executable: ANDROID_VERSION_CODE for ${target} is \"${version_code}\"; it must "
                            "be a positive whole number.")
    endif()
    if(version_name STREQUAL "")
        if(NOT PROJECT_VERSION STREQUAL "")
            set(version_name "${PROJECT_VERSION}")
        else()
            set(version_name 0.1.0)
        endif()
    endif()

    # The templates' values. SDLActivity runs SDL_main from the library its getLibraries() names last, lib<target>.so.
    # SDL's own template names it libmain.so instead, but AGP builds every target's library into one directory for each
    # ABI, so each app's library is named after it.
    set(ASPIRE_ANDROID_TARGET "${target}")
    set(ASPIRE_ANDROID_LIBRARY "${target}")
    set(ASPIRE_ANDROID_PACKAGE "${package}")
    _aspire_android_xml(ASPIRE_ANDROID_LABEL "${label}")
    set(ASPIRE_ANDROID_VERSION_CODE "${version_code}")
    _aspire_android_groovy(ASPIRE_ANDROID_VERSION_NAME "${version_name}")
    set(ASPIRE_ANDROID_COMPILE_SDK "${_compile_sdk}")
    set(ASPIRE_ANDROID_BUILD_TOOLS "${_build_tools}")
    set(ASPIRE_ANDROID_NDK_VERSION "${_ndk_version}")
    set(ASPIRE_ANDROID_MIN_SDK "${ANDROID_PLATFORM_LEVEL}")
    cmake_path(GET CMAKE_CURRENT_FUNCTION_LIST_DIR PARENT_PATH _source_dir)
    _aspire_android_groovy(ASPIRE_ANDROID_SOURCE_DIR "${_source_dir}")
    _aspire_android_groovy(ASPIRE_ANDROID_NATIVE_BUILD "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/android/CMakeLists.txt")
    _aspire_android_groovy(ASPIRE_ANDROID_VCPKG_INSTALLED_DIR "${CMAKE_BINARY_DIR}/android/vcpkg_installed")

    # Android Studio needs the SDK and CMake in local.properties when it's started from the Dock or a menu, without a
    # shell's environment. Gradle takes the same CMake from there, the one that configured this build.
    set(_properties "")
    if(DEFINED ENV{ANDROID_HOME})
        file(TO_CMAKE_PATH "$ENV{ANDROID_HOME}" _sdk)
        list(APPEND _properties "sdk.dir=${_sdk}")
    endif()
    cmake_path(GET CMAKE_COMMAND PARENT_PATH _cmake_dir)
    cmake_path(GET _cmake_dir PARENT_PATH _cmake_dir)
    list(APPEND _properties "cmake.dir=${_cmake_dir}")
    list(JOIN _properties "\n" ASPIRE_ANDROID_LOCAL_PROPERTIES)
    string(REPLACE "\\" "\\\\" ASPIRE_ANDROID_LOCAL_PROPERTIES "${ASPIRE_ANDROID_LOCAL_PROPERTIES}")

    # configure_file rewrites a file only when it changes, so configuring again doesn't make Gradle build again. It
    # also reconfigures when a template changes, and keeps the wrapper script executable.
    set(_templates "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/android/project")
    set(_project "${CMAKE_CURRENT_BINARY_DIR}/${target}-android")
    foreach(_file IN ITEMS
            build.gradle
            gradle.properties
            gradlew
            gradlew.bat
            gradle/wrapper/gradle-wrapper.jar
            gradle/wrapper/gradle-wrapper.properties)
        configure_file("${_templates}/${_file}" "${_project}/${_file}" COPYONLY)
    endforeach()
    foreach(_file IN ITEMS
            settings.gradle
            local.properties
            app/build.gradle
            app/src/main/AndroidManifest.xml)
        configure_file("${_templates}/${_file}.in" "${_project}/${_file}" @ONLY)
    endforeach()

    # The activity is in the app's package, so remove the one from an earlier package.
    string(REPLACE "." "/" _package_dir "${package}")
    set(_activity "${_project}/app/src/main/java/${_package_dir}/AspireActivity.java")
    file(GLOB_RECURSE _stale "${_project}/app/src/main/java/*")
    list(REMOVE_ITEM _stale "${_activity}")
    if(_stale)
        file(REMOVE ${_stale})
    endif()
    configure_file("${_templates}/app/src/main/java/AspireActivity.java.in" "${_activity}" @ONLY)

    # Gradle runs at build time, with the environment of whatever runs the build.
    # Give it the SDK and JDK that cmake/android-toolchain.cmake found instead, so a
    # JAVA_HOME that's wrong or unset there can't break it, and the CMake that
    # configured this build first on PATH, for the Android Gradle plugin to find.
    cmake_path(GET CMAKE_COMMAND PARENT_PATH _cmake_bin)
    set(_gradle "${CMAKE_COMMAND}" -E env)
    if(NOT DEFINED ENV{JAVA_HOME})
        list(APPEND _gradle --unset=JAVA_HOME)
    endif()
    list(APPEND _gradle --modify "PATH=path_list_prepend:${_cmake_bin}")
    foreach(_variable IN ITEMS ANDROID_HOME JAVA_HOME)
        if(DEFINED ENV{${_variable}})
            list(APPEND _gradle "${_variable}=$ENV{${_variable}}")
        endif()
    endforeach()
    if(CMAKE_HOST_WIN32)
        list(APPEND _gradle "${_project}/gradlew.bat")
    else()
        list(APPEND _gradle "${_project}/gradlew")
    endif()
    list(APPEND _gradle -p "${_project}")

    # USES_TERMINAL puts the Gradle builds in Ninja's console pool, so they run one at a time and don't install into
    # the vcpkg root they share at once.
    add_custom_target(${target}-apk-debug
        COMMAND ${_gradle} assembleDebug
        WORKING_DIRECTORY "${_project}"
        COMMENT "Building the ${target} debug APK"
        USES_TERMINAL
        VERBATIM
    )
    add_custom_target(${target}-apk-release
        COMMAND ${_gradle} assembleRelease
        WORKING_DIRECTORY "${_project}"
        COMMENT "Building the unsigned ${target} release APK"
        USES_TERMINAL
        VERBATIM
    )
    add_custom_target(${target}-apk)
    add_dependencies(${target}-apk ${target}-apk-debug ${target}-apk-release)

    # apk-debug, apk-release and apk build every app's.
    foreach(_aggregate IN ITEMS apk-debug apk-release apk)
        if(NOT TARGET ${_aggregate})
            add_custom_target(${_aggregate})
        endif()
    endforeach()
    add_dependencies(apk-debug ${target}-apk-debug)
    add_dependencies(apk-release ${target}-apk-release)
    add_dependencies(apk ${target}-apk)

    find_program(ADB_EXECUTABLE adb HINTS "$ENV{ANDROID_HOME}/platform-tools")
    set(_run_apk
        "${CMAKE_COMMAND}"
        "-DADB=${ADB_EXECUTABLE}"
        "-DAPK=${_project}/app/build/outputs/apk/debug/${target}-debug.apk"
        "-DPACKAGE=${package}"
        -DACTIVITY=.AspireActivity
    )
    set(_run_apk_script "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/run-apk.cmake")

    # Builds the debug APK, installs it on the device or emulator adb is connected
    # to, and starts the app there, as Android Studio's Run does.
    add_custom_target(${target}-apk-run
        COMMAND ${_run_apk} -DLAUNCH=ON -P "${_run_apk_script}"
        COMMENT "Installing and starting ${target}"
        USES_TERMINAL
        VERBATIM
    )
    add_dependencies(${target}-apk-run ${target}-apk-debug)

    add_custom_target(${target}-run-emulator
        COMMAND ${_run_apk} -DLAUNCH=ON -DEMULATOR_ONLY=ON -P "${_run_apk_script}"
        COMMENT "Installing and starting ${target} on a running Android emulator"
        USES_TERMINAL
        VERBATIM
    )
    add_dependencies(${target}-run-emulator ${target}-apk-debug)

    # Installs the debug APK, starts the app, and checks it keeps running. It's
    # skipped when nothing is connected. The release APK is unsigned, so it can't be
    # installed. The apps' tests share the device, so they run one at a time.
    if(BUILD_TESTING)
        add_test(NAME ${target}-apk-smoke
            COMMAND ${_run_apk}
                "-DOUTPUT_DIR=${CMAKE_BINARY_DIR}/${target}-apk-smoke"
                -P "${_run_apk_script}"
        )
        set_tests_properties(${target}-apk-smoke PROPERTIES
            SKIP_RETURN_CODE 77
            TIMEOUT 300
            RESOURCE_LOCK android-device
        )
    endif()
endfunction()
