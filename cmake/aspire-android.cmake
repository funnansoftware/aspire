include_guard(GLOBAL)

include(ExternalProject)

# Android packaging for aspire_add_executable, in cmake/aspire-executable.cmake.
#
# The CMake build builds each app's library, lib<name>.so, and stages it for each ABI in android/libs/<name>/<abi> in
# the build directory, with the shared libraries it needs. It builds its own ABI itself, and each other ABI in
# ASPIRE_ANDROID_ABIS in a build of its own, in android/abi/<abi>, which builds only the apps and stages them in the same
# place. A Gradle project generated for each app from the templates in cmake/android/project packages what's staged,
# with SDL's Java activity, into the app's APKs. Gradle builds no native code.

if(ANDROID AND NOT ASPIRE_ANDROID_ABI_BUILD)
    set(ASPIRE_ANDROID_ABIS "arm64-v8a;x86_64" CACHE STRING
        "The Android ABIs each app's APK packages. This build's own ABI is packaged even if it's not listed.")
endif()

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

# The directory each Android build stages the apps' libraries and assets in: android in the build directory, or, in a
# build of another ABI, its parent build's.
function(_aspire_android_staging_dir out)
    if(ASPIRE_ANDROID_STAGING_DIR)
        set(${out} "${ASPIRE_ANDROID_STAGING_DIR}" PARENT_SCOPE)
    else()
        set(${out} "${CMAKE_BINARY_DIR}/android" PARENT_SCOPE)
    endif()
endfunction()

# The vcpkg triplet that builds an ABI's dependencies, from cmake/triplets.
function(_aspire_android_triplet out abi)
    if(abi STREQUAL "arm64-v8a")
        set(${out} arm64-android-sdl PARENT_SCOPE)
    elseif(abi STREQUAL "x86_64")
        set(${out} x64-android-sdl PARENT_SCOPE)
    else()
        message(FATAL_ERROR "There's no vcpkg triplet for the Android ABI ${abi}. Add one to cmake/triplets and to "
                            "_aspire_android_triplet in cmake/aspire-android.cmake.")
    endif()
endfunction()

# Adds <target>-android-libraries, which stages <target>'s library for this build's ABI with the shared libraries it
# needs, and makes aspire-android-libraries, which stages every app's, depend on it. Every Android build has both,
# including the builds of other ABIs.
function(_aspire_android_stage_libraries target)
    _aspire_android_staging_dir(_staging)

    # The libraries an app needs beyond Android's own: vcpkg's, in this build's configuration, and the NDK's libc++.
    set(_search_path
        "${VCPKG_INSTALLED_DIR}/${VCPKG_TARGET_TRIPLET}/$<$<CONFIG:Debug>:debug/>lib"
        "${CMAKE_SYSROOT}/usr/lib/${CMAKE_LIBRARY_ARCHITECTURE}"
    )
    # The app's library first, then any the app loads itself, such as plugins, which _aspire_android_package_plugins
    # adds.
    add_custom_target(${target}-android-libraries
        COMMAND "${CMAKE_COMMAND}"
            "-DLIBRARIES=$<TARGET_FILE:${target}>;$<TARGET_GENEX_EVAL:${target},$<TARGET_PROPERTY:${target},_ASPIRE_ANDROID_LIBRARIES>>"
            "-DREADELF=${CMAKE_READELF}"
            "-DSEARCH_PATH=${_search_path}"
            "-DOUTPUT_DIR=${_staging}/libs/${target}/${ANDROID_ABI}"
            -P "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/android/stage-libraries.cmake"
        COMMENT "Staging ${target}'s ${ANDROID_ABI} libraries"
        VERBATIM
    )
    add_dependencies(${target}-android-libraries ${target})

    if(NOT TARGET aspire-android-libraries)
        add_custom_target(aspire-android-libraries)
    endif()
    add_dependencies(aspire-android-libraries ${target}-android-libraries)
endfunction()

# Stages every plugin aspire_add_plugin adds, before or after this is called, with <target>'s library, so its APK installs
# them in the app's native library directory, where aspire::core::PluginLoader finds them on Android. Plugins are
# usually added after the apps that load them, so this waits until the top-level directory is done.
function(_aspire_android_package_plugins target)
    # A deferred call reads its arguments' variables when it runs, so put the target's name in it now.
    cmake_language(EVAL CODE
        "cmake_language(DEFER DIRECTORY [[${CMAKE_SOURCE_DIR}]] CALL _aspire_android_stage_plugins [[${target}]])")
endfunction()

function(_aspire_android_stage_plugins target)
    get_property(_plugins GLOBAL PROPERTY ASPIRE_PLUGIN_TARGETS)
    if(NOT _plugins)
        message(WARNING "${target} packages plugins, but no plugin was added with aspire_add_plugin.")
    endif()
    foreach(_plugin IN LISTS _plugins)
        set_property(TARGET ${target} APPEND PROPERTY _ASPIRE_ANDROID_LIBRARIES "$<TARGET_FILE:${_plugin}>")
        add_dependencies(${target}-android-libraries ${_plugin})
    endforeach()
endfunction()

# Records assets for <target>'s APK, for <target>-android-assets to stage: each source, a file or a directory, goes into
# destination, "" for the top. paths are the paths of the files they hold among the app's assets.
function(_aspire_android_add_assets target destination sources paths)
    # AGP leaves these out of an APK's assets without an error, so the app would miss them.
    foreach(_path IN LISTS paths)
        string(REPLACE "/" ";" _parts "${_path}")
        list(POP_BACK _parts _name)
        foreach(_directory IN LISTS _parts)
            if(_directory MATCHES "^[._]")
                message(FATAL_ERROR "aspire_add_assets: ${target}'s asset ${_path} is in a directory whose name starts "
                                    "with \".\" or \"_\", which Android leaves out of the APK. Rename it.")
            endif()
        endforeach()
        if(_name MATCHES "^\\.|~$")
            message(FATAL_ERROR "aspire_add_assets: ${target}'s asset ${_path} starts with \".\" or ends with \"~\", "
                                "which Android leaves out of the APK. Rename it.")
        endif()
        if(_path STREQUAL "aspire-assets.txt")
            message(FATAL_ERROR "aspire_add_assets: ${target}'s asset ${_path} has the name of the list of its assets "
                                "that cmake/android/stage-assets.cmake writes. Rename it.")
        endif()
    endforeach()

    if(destination STREQUAL "")
        set(destination ".")
    endif()
    foreach(_source IN LISTS sources)
        set_property(TARGET ${target} APPEND PROPERTY _ASPIRE_ASSET_SOURCES "${_source}")
        set_property(TARGET ${target} APPEND PROPERTY _ASPIRE_ASSET_DESTINATIONS "${destination}")
    endforeach()
endfunction()

# Adds a build of every ABI in ASPIRE_ANDROID_ABIS but this build's, once, and returns their targets. Each is
# configured like this build, as its preset configured it, for the other ABI, and builds aspire-android-libraries.
function(_aspire_android_add_abi_builds out)
    get_property(_added GLOBAL PROPERTY _ASPIRE_ANDROID_ABI_BUILDS_ADDED)
    if(_added)
        get_property(_builds GLOBAL PROPERTY _ASPIRE_ANDROID_ABI_BUILDS)
        set(${out} "${_builds}" PARENT_SCOPE)
        return()
    endif()

    _aspire_android_staging_dir(_staging)
    cmake_path(GET CMAKE_CURRENT_FUNCTION_LIST_DIR PARENT_PATH _source_dir)
    set(_builds "")
    foreach(_abi IN LISTS ASPIRE_ANDROID_ABIS)
        if(_abi STREQUAL ANDROID_ABI)
            continue()
        endif()
        _aspire_android_triplet(_triplet "${_abi}")

        set(_cache_args
            "-DANDROID_ABI:STRING=${_abi}"
            "-DVCPKG_TARGET_TRIPLET:STRING=${_triplet}"
            "-DBUILD_TESTING:BOOL=OFF"
            "-DASPIRE_ANDROID_ABI_BUILD:BOOL=ON"
            "-DASPIRE_ANDROID_STAGING_DIR:PATH=${_staging}"
        )
        foreach(_variable IN ITEMS
                CMAKE_TOOLCHAIN_FILE
                CMAKE_PROJECT_TOP_LEVEL_INCLUDES
                CMAKE_MAKE_PROGRAM
                CMAKE_BUILD_TYPE
                CMAKE_C_FLAGS
                CMAKE_CXX_FLAGS
                CMAKE_EXPORT_COMPILE_COMMANDS
                ANDROID_PLATFORM
                ANDROID_STL
                VCPKG_CHAINLOAD_TOOLCHAIN_FILE
                VCPKG_OVERLAY_TRIPLETS
                VCPKG_OVERLAY_PORTS
                VCPKG_HOST_TRIPLET
                VCPKG_MANIFEST_FEATURES
                VCPKG_MANIFEST_NO_DEFAULT_FEATURES
                VCPKG_INSTALL_OPTIONS)
            if(DEFINED CACHE{${_variable}})
                get_property(_type CACHE ${_variable} PROPERTY TYPE)
                if(_type STREQUAL "UNINITIALIZED" OR _type STREQUAL "INTERNAL")
                    set(_type STRING)
                endif()
                list(APPEND _cache_args "-D${_variable}:${_type}=$CACHE{${_variable}}")
            endif()
        endforeach()

        # BUILD_ALWAYS lets the build's own generator decide what's out of date. It's left out of ALL: the APK targets
        # build it.
        ExternalProject_Add(aspire-android-${_abi}
            SOURCE_DIR "${_source_dir}"
            PREFIX "${_staging}/abi"
            BINARY_DIR "${_staging}/abi/${_abi}"
            CMAKE_CACHE_ARGS ${_cache_args}
            BUILD_COMMAND "${CMAKE_COMMAND}" --build <BINARY_DIR> --target aspire-android-libraries
            BUILD_ALWAYS ON
            INSTALL_COMMAND ""
            EXCLUDE_FROM_ALL ON
            USES_TERMINAL_CONFIGURE ON
            USES_TERMINAL_BUILD ON
        )
        list(APPEND _builds aspire-android-${_abi})
    endforeach()

    set_property(GLOBAL PROPERTY _ASPIRE_ANDROID_ABI_BUILDS_ADDED TRUE)
    set_property(GLOBAL PROPERTY _ASPIRE_ANDROID_ABI_BUILDS "${_builds}")
    set(${out} "${_builds}" PARENT_SCOPE)
endfunction()

# Generates the Gradle project that packages <target>, and adds its APK targets and smoke test. An empty package,
# label, version code or version name takes its default, as aspire_add_executable describes. An exit message is
# ANDROID_EXIT_MESSAGE's regular expression, for an app that runs to the end; empty for one that keeps running.
function(_aspire_android_add_package target package label version_code version_name exit_message)
    # The SDK platform and build tools the projects compile against. Keep them aligned with ANDROID_PLATFORM and
    # ANDROID_BUILD_TOOLS in .devcontainer/android/Dockerfile.
    set(_compile_sdk 36)
    set(_build_tools 36.0.0)

    # Gradle strips the libraries with the NDK this build uses, which cmake/android-toolchain.cmake chose. AGP needs its
    # version as well as its path.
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

    # SDL's Java classes, which vcpkg builds with SDL for this build's triplet; they're the same for every ABI.
    file(GLOB _sdl_jar "${VCPKG_INSTALLED_DIR}/${VCPKG_TARGET_TRIPLET}/share/java/SDL3/SDL3-*.jar")
    list(FILTER _sdl_jar EXCLUDE REGEX "-(sources|javadoc)\\.jar$")
    list(LENGTH _sdl_jar _sdl_jars)
    if(NOT _sdl_jars EQUAL 1)
        message(FATAL_ERROR "aspire_add_executable: vcpkg must provide exactly one SDL3 Java JAR in "
                            "${VCPKG_INSTALLED_DIR}/${VCPKG_TARGET_TRIPLET}/share/java/SDL3, for ${target}'s APK. Check "
                            "that a JDK 17 and Android SDK platform ${_compile_sdk} are installed.")
    endif()

    # Every ABI the APK packages, and the builds that build the others.
    set(_abis "${ANDROID_ABI}")
    foreach(_abi IN LISTS ASPIRE_ANDROID_ABIS)
        _aspire_android_triplet(_triplet "${_abi}")
        list(APPEND _abis "${_abi}")
    endforeach()
    list(REMOVE_DUPLICATES _abis)
    _aspire_android_add_abi_builds(_abi_builds)

    # Take away the libraries of an ABI that's no longer packaged.
    _aspire_android_staging_dir(_staging)
    set(_libraries "${_staging}/libs/${target}")
    file(GLOB _staged_abis LIST_DIRECTORIES true "${_libraries}/*")
    foreach(_staged IN LISTS _staged_abis)
        cmake_path(GET _staged FILENAME _abi)
        if(NOT _abi IN_LIST _abis)
            file(REMOVE_RECURSE "${_staged}")
        endif()
    endforeach()

    # The templates' values. SDLActivity runs SDL_main from the library its getLibraries() names last, lib<target>.so.
    # SDL's own template names it libmain.so instead, but every app's library is staged and built with the others, so
    # each is named after its app.
    set(ASPIRE_ANDROID_TARGET "${target}")
    set(ASPIRE_ANDROID_LIBRARY "${target}")
    set(ASPIRE_ANDROID_PACKAGE "${package}")
    _aspire_android_xml(ASPIRE_ANDROID_LABEL "${label}")
    set(ASPIRE_ANDROID_VERSION_CODE "${version_code}")
    _aspire_android_groovy(ASPIRE_ANDROID_VERSION_NAME "${version_name}")
    set(ASPIRE_ANDROID_COMPILE_SDK "${_compile_sdk}")
    set(ASPIRE_ANDROID_BUILD_TOOLS "${_build_tools}")
    set(ASPIRE_ANDROID_MIN_SDK "${ANDROID_PLATFORM_LEVEL}")
    set(ASPIRE_ANDROID_NDK_VERSION "${_ndk_version}")
    _aspire_android_groovy(ASPIRE_ANDROID_NDK_DIR "${CMAKE_ANDROID_NDK}")
    _aspire_android_groovy(ASPIRE_ANDROID_BUILD_DIR "${CMAKE_BINARY_DIR}")
    _aspire_android_groovy(ASPIRE_ANDROID_LIBRARIES_DIR "${_libraries}")
    _aspire_android_groovy(ASPIRE_ANDROID_ASSETS_DIR "${_staging}/assets/${target}")
    _aspire_android_groovy(ASPIRE_ANDROID_SDL_JAR "${_sdl_jar}")
    list(JOIN _abis "', '" ASPIRE_ANDROID_ABIS_GROOVY)

    # Android Studio needs the SDK in local.properties when it's started from the Dock or a menu, without a shell's
    # environment.
    set(ASPIRE_ANDROID_LOCAL_PROPERTIES "")
    if(DEFINED ENV{ANDROID_HOME})
        file(TO_CMAKE_PATH "$ENV{ANDROID_HOME}" _sdk)
        string(REPLACE "\\" "\\\\" ASPIRE_ANDROID_LOCAL_PROPERTIES "sdk.dir=${_sdk}")
    endif()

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

    # Stages the app's assets, from what aspire_add_assets recorded, which is complete when the build is generated.
    set(_asset_list "${CMAKE_CURRENT_BINARY_DIR}/${target}-android-assets.cmake")
    file(GENERATE OUTPUT "${_asset_list}" CONTENT
        "set(SOURCES [==[$<TARGET_PROPERTY:${target},_ASPIRE_ASSET_SOURCES>]==])
set(DESTINATIONS [==[$<TARGET_PROPERTY:${target},_ASPIRE_ASSET_DESTINATIONS>]==])
")
    add_custom_target(${target}-android-assets
        COMMAND "${CMAKE_COMMAND}"
            "-DASSET_LIST=${_asset_list}"
            "-DOUTPUT_DIR=${_staging}/assets/${target}"
            -P "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/android/stage-assets.cmake"
        COMMENT "Staging ${target}'s assets"
        VERBATIM
    )

    # Stages everything the APKs package: the app's libraries for every ABI, and its assets.
    add_custom_target(${target}-apk-stage)
    add_dependencies(${target}-apk-stage ${target}-android-libraries ${target}-android-assets ${_abi_builds})

    # Gradle runs at build time, with the environment of whatever runs the build.
    # Give it the SDK and JDK that cmake/android-toolchain.cmake found instead, so a
    # JAVA_HOME that's wrong or unset there can't break it.
    set(_gradle "${CMAKE_COMMAND}" -E env)
    if(NOT DEFINED ENV{JAVA_HOME})
        list(APPEND _gradle --unset=JAVA_HOME)
    endif()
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

    # USES_TERMINAL puts the Gradle builds in Ninja's console pool, so they run one at a time.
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
    add_dependencies(${target}-apk-debug ${target}-apk-stage)
    add_dependencies(${target}-apk-release ${target}-apk-stage)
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
        "-DLOG_TAG=${target}"
    )
    if(NOT exit_message STREQUAL "")
        list(APPEND _run_apk "-DEXIT_MESSAGE=${exit_message}")
    endif()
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

    # Installs the debug APK, starts the app, and checks it keeps running, or, with
    # an exit message, that it writes it and finishes. It's skipped when nothing is
    # connected. The release APK is unsigned, so it can't be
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
