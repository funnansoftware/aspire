include_guard(GLOBAL)

include(GNUInstallDirs)
include("${CMAKE_CURRENT_LIST_DIR}/aspire-android.cmake")

#[=======================================================================[.rst:
aspire_add_executable
---------------------

Adds an app, built and installed as each platform runs it.

.. code-block:: cmake

  aspire_add_executable(<name>
                        [ANDROID_PACKAGE <application-id>]
                        [ANDROID_LABEL <label>]
                        [ANDROID_VERSION_CODE <code>]
                        [ANDROID_VERSION_NAME <version>]
                        [<source>...])

The target is ``<name>``. Add more sources or libraries to it as to any other target.

- On the desktop it's an executable, installed into ``CMAKE_INSTALL_BINDIR``.
- With Emscripten it's a page, ``<name>.html``, whose memory can grow. It's installed into
  ``CMAKE_INSTALL_DATADIR/<name>`` with its ``.js`` and ``.wasm``, and its ``.data`` when it preloads files.
- On Android it's a shared library, ``lib<name>.so``, which SDL's Java activity loads and runs from the ``SDL_main``
  that ``<SDL3/SDL_main.h>`` makes of the app's ``main`` or callbacks. The app is packaged by a Gradle project
  generated from ``cmake/android/project`` into ``<name>-android`` in the current binary directory, which builds the
  library for every ABI itself, and these targets and test are added:

  ``<name>-apk-debug``, ``<name>-apk-release``, ``<name>-apk``
    Build the debug APK, the unsigned release APK, or both, as
    ``<name>-android/app/build/outputs/apk/<debug|release>/<name>-<debug|release-unsigned>.apk``. ``apk-debug``,
    ``apk-release`` and ``apk`` build every app's.
  ``<name>-apk-run``, ``<name>-run-emulator``
    Build the debug APK, install it, and start the app, on the device adb is connected to or on a booted emulator.
  ``<name>-apk-smoke``
    A test that installs and starts the debug APK and checks the app keeps running, skipped when adb has no device.

  The Android options default to the name: for ``srd-lite``, the application ID ``org.aspire.srd_lite`` and the label
  ``Srd Lite``, which the launcher shows. ``ANDROID_VERSION_CODE`` defaults to 1, and ``ANDROID_VERSION_NAME`` to
  ``PROJECT_VERSION``, or ``0.1.0`` without one.

Include this file before adding any app. An app whose dependencies don't build for a platform should skip it before
calling this.
#]=======================================================================]
function(aspire_add_executable name)
    cmake_parse_arguments(PARSE_ARGV 1 arg "" "ANDROID_PACKAGE;ANDROID_LABEL;ANDROID_VERSION_CODE;ANDROID_VERSION_NAME"
                          "")
    if(arg_KEYWORDS_MISSING_VALUES)
        message(FATAL_ERROR "aspire_add_executable: ${arg_KEYWORDS_MISSING_VALUES} for ${name} needs a value.")
    endif()

    if(ANDROID)
        add_library(${name} SHARED ${arg_UNPARSED_ARGUMENTS})

        # Gradle's native build, from cmake/android/CMakeLists.txt, only needs the library.
        if(NOT ASPIRE_ANDROID_GRADLE_BUILD)
            _aspire_android_add_package(${name} "${arg_ANDROID_PACKAGE}" "${arg_ANDROID_LABEL}"
                                        "${arg_ANDROID_VERSION_CODE}" "${arg_ANDROID_VERSION_NAME}")
        endif()
        return()
    endif()

    add_executable(${name} ${arg_UNPARSED_ARGUMENTS})

    if(EMSCRIPTEN)
        set_target_properties(${name} PROPERTIES SUFFIX ".html")
        target_link_options(${name} PRIVATE "-sALLOW_MEMORY_GROWTH=1")

        set(_base "$<TARGET_FILE_DIR:${name}>/$<TARGET_FILE_BASE_NAME:${name}>")
        install(FILES
            "$<TARGET_FILE:${name}>"
            "${_base}.js"
            "${_base}.wasm"
            DESTINATION "${CMAKE_INSTALL_DATADIR}/${name}"
        )
        # Emscripten writes the package only when the app preloads files with --preload-file.
        install(FILES "${_base}.data" DESTINATION "${CMAKE_INSTALL_DATADIR}/${name}" OPTIONAL)
    else()
        install(TARGETS ${name} RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}")
    endif()
endfunction()
