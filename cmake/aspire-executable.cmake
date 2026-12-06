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
                        [ANDROID_PLUGINS]
                        [ANDROID_EXIT_MESSAGE <regex>]
                        [<source>...])

The target is ``<name>``. Add more sources or libraries to it as to any other target.

- On the desktop it's an executable, installed into ``CMAKE_INSTALL_BINDIR``.
- With Emscripten it's a page, ``<name>.html``, whose memory can grow. It's installed into
  ``CMAKE_INSTALL_DATADIR/<name>`` with its ``.js`` and ``.wasm``, and its ``.data`` when it preloads files.
- On Android it's a shared library, ``lib<name>.so``, which SDL's Java activity loads and runs from the ``SDL_main``
  that ``<SDL3/SDL_main.h>`` makes of the app's ``main`` or callbacks. The build builds it for its own ABI, and for each
  other ABI in ``ASPIRE_ANDROID_ABIS`` in a build of its own, and stages it with the shared libraries it needs. A
  Gradle project generated from ``cmake/android/project`` into ``<name>-android`` in the current binary directory
  packages what's staged, and these targets and test are added:

  ``<name>-apk-debug``, ``<name>-apk-release``, ``<name>-apk``
    Build the debug APK, the unsigned release APK, or both, as
    ``<name>-android/app/build/outputs/apk/<debug|release>/<name>-<debug|release-unsigned>.apk``. ``apk-debug``,
    ``apk-release`` and ``apk`` build every app's. The libraries in both are this build's configuration's.
  ``<name>-apk-stage``
    Stage the app's libraries for every ABI, and its assets, for Gradle run on its own or from Android Studio.
  ``<name>-apk-run``, ``<name>-run-emulator``
    Build the debug APK, install it, and start the app, on the device adb is connected to or on a booted emulator.
  ``<name>-apk-smoke``
    A test that installs and starts the debug APK and checks the app keeps running, skipped when adb has no device.

  The Android options default to the name: for ``srd-lite``, the application ID ``org.aspire.srd_lite`` and the label
  ``Srd Lite``, which the launcher shows. ``ANDROID_VERSION_CODE`` defaults to 1, and ``ANDROID_VERSION_NAME`` to
  ``PROJECT_VERSION``, or ``0.1.0`` without one.

  ``ANDROID_PLUGINS`` packages every plugin added with ``aspire_add_plugin``, before or after this call, in the APK's
  native libraries, which Android installs in the app's native library directory. ``ANDROID_EXIT_MESSAGE`` is for an
  app that runs to the end and exits, such as a command-line tool: its smoke test passes when the app writes a line
  matching ``<regex>`` and finishes without crashing, rather than when it keeps running, and ``<name>-apk-run`` and
  ``<name>-run-emulator`` wait for it to finish and print what it wrote.

  An Android app's standard output and standard error go to the device log, a line at a time, tagged with its name.

Include this file before adding any app. An app whose dependencies don't build for a platform should skip it before
calling this.
#]=======================================================================]
function(aspire_add_executable name)
    cmake_parse_arguments(PARSE_ARGV 1 arg "ANDROID_PLUGINS"
                          "ANDROID_PACKAGE;ANDROID_LABEL;ANDROID_VERSION_CODE;ANDROID_VERSION_NAME;ANDROID_EXIT_MESSAGE" "")
    if(arg_KEYWORDS_MISSING_VALUES)
        message(FATAL_ERROR "aspire_add_executable: ${arg_KEYWORDS_MISSING_VALUES} for ${name} needs a value.")
    endif()

    if(ANDROID)
        # The startup code makes the directory AspireActivity copies the app's assets into the working one, and sends
        # standard output and standard error to the device log.
        add_library(${name} SHARED ${arg_UNPARSED_ARGUMENTS}
                    "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/android/AssetDirectory.cpp"
                    "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/android/StandardStreams.cpp")
        target_compile_definitions(${name} PRIVATE "ASPIRE_ANDROID_LOG_TAG=\"${name}\"")
        target_link_libraries(${name} PRIVATE log)
        _aspire_android_stage_libraries(${name})
        if(arg_ANDROID_PLUGINS)
            _aspire_android_package_plugins(${name})
        endif()

        # A build of another ABI, from cmake/aspire-android.cmake, only stages the libraries.
        if(NOT ASPIRE_ANDROID_ABI_BUILD)
            _aspire_android_add_package(${name} "${arg_ANDROID_PACKAGE}" "${arg_ANDROID_LABEL}"
                                        "${arg_ANDROID_VERSION_CODE}" "${arg_ANDROID_VERSION_NAME}"
                                        "${arg_ANDROID_EXIT_MESSAGE}")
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

#[=======================================================================[.rst:
aspire_add_assets
-----------------

Adds files an app reads at run time, such as its data, textures and fonts, to an app added with
``aspire_add_executable``.

.. code-block:: cmake

  aspire_add_assets(<target> [DESTINATION <directory>] [FILES <file>...] [DIRECTORIES <directory>...])

Each file is placed in ``DESTINATION``, a directory among the app's assets, under its own name, and each directory is
placed there with everything in it, under its own name, as ``install(DIRECTORY)`` places a directory named without a
trailing slash. Without ``DESTINATION`` they're placed at the top. Relative paths are relative to the current source
directory. For instance, srd-lite reads ``config/Game.json`` and a tilesheet in ``assets/kenney/1-bit-pack/Tilesheet``::

  aspire_add_assets(srd-lite DIRECTORIES config database)
  aspire_add_assets(srd-lite DESTINATION assets/kenney/1-bit-pack/Tilesheet FILES "${CMAKE_SOURCE_DIR}/.../tiles.png")

The app finds them under ``SDL_GetBasePath()`` on every platform:

- On the desktop they're copied next to the executable whenever they change, and installed beside it.
- With Emscripten they're preloaded into the page's ``.data`` package, at the root of its file system.
- On Android they're packaged in the APK's assets. ``SDL_GetBasePath()`` is ``"./"`` there, and SDL reads a relative
  path from the assets. Before the app starts, ``AspireActivity`` also copies them out of the APK into the app's files
  directory whenever the APK has changed, and the app's startup code makes that the working directory, so
  ``std::filesystem`` and ``std::ifstream`` read them too. Android leaves out assets whose names start with ``.``, and
  directories whose names start with ``_``, so those are errors.
#]=======================================================================]
function(aspire_add_assets target)
    cmake_parse_arguments(PARSE_ARGV 1 arg "" "DESTINATION" "FILES;DIRECTORIES")
    if(arg_UNPARSED_ARGUMENTS OR arg_KEYWORDS_MISSING_VALUES)
        message(FATAL_ERROR "aspire_add_assets: name ${target}'s assets with FILES and DIRECTORIES, and where they go "
                            "with DESTINATION; \"${arg_UNPARSED_ARGUMENTS}${arg_KEYWORDS_MISSING_VALUES}\" isn't one.")
    endif()
    if(NOT TARGET ${target})
        message(FATAL_ERROR "aspire_add_assets: ${target} isn't a target. Add it with aspire_add_executable first.")
    endif()

    # The destination, relative to the top of the app's assets, with no slashes around it: "" for the top.
    set(_destination "${arg_DESTINATION}")
    string(REGEX REPLACE "^/+|/+$" "" _destination "${_destination}")
    if(_destination MATCHES "(^|/)\\.\\.?(/|$)")
        message(FATAL_ERROR "aspire_add_assets: ${target}'s DESTINATION \"${arg_DESTINATION}\" can't go up a directory.")
    endif()
    set(_prefix "")
    if(NOT _destination STREQUAL "")
        set(_prefix "${_destination}/")
    endif()

    # Each source, and the path of every file it holds among the app's assets.
    set(_sources "")
    set(_inputs "")
    set(_paths "")
    foreach(_kind IN ITEMS FILES DIRECTORIES)
        foreach(_source IN LISTS arg_${_kind})
            cmake_path(ABSOLUTE_PATH _source BASE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}" NORMALIZE)
            string(REGEX REPLACE "/+$" "" _source "${_source}")
            cmake_path(GET _source FILENAME _name)
            if(_kind STREQUAL "FILES")
                if(NOT EXISTS "${_source}" OR IS_DIRECTORY "${_source}")
                    message(FATAL_ERROR "aspire_add_assets: ${target}'s asset ${_source} isn't a file.")
                endif()
                list(APPEND _inputs "${_source}")
                list(APPEND _paths "${_prefix}${_name}")
            else()
                if(NOT IS_DIRECTORY "${_source}")
                    message(FATAL_ERROR "aspire_add_assets: ${target}'s asset ${_source} isn't a directory.")
                endif()
                # CONFIGURE_DEPENDS configures again when a file is added or removed.
                file(GLOB_RECURSE _contents RELATIVE "${_source}" CONFIGURE_DEPENDS "${_source}/*")
                foreach(_file IN LISTS _contents)
                    list(APPEND _inputs "${_source}/${_file}")
                    list(APPEND _paths "${_prefix}${_name}/${_file}")
                endforeach()
            endif()
            list(APPEND _sources "${_source}")
        endforeach()
    endforeach()

    if(ANDROID)
        # The build of another ABI stages only libraries.
        if(ASPIRE_ANDROID_ABI_BUILD)
            return()
        endif()
        _aspire_android_add_assets(${target} "${_destination}" "${_sources}" "${_paths}")
        return()
    endif()

    if(EMSCRIPTEN)
        # Emscripten reads "@" as the separator between a file and where it goes, and "@@" as an "@" in the file.
        foreach(_source IN LISTS _sources)
            cmake_path(GET _source FILENAME _name)
            string(REPLACE "@" "@@" _preloaded "${_source}")
            target_link_options(${target} PRIVATE "--preload-file=${_preloaded}@/${_prefix}${_name}")
        endforeach()
        set_property(TARGET ${target} APPEND PROPERTY LINK_DEPENDS ${_inputs})
        return()
    endif()

    # On the desktop, copy them next to the executable before it's built, and again whenever one changes. The stamp
    # records the last copy; each call has its own.
    get_property(_groups TARGET ${target} PROPERTY _ASPIRE_ASSET_GROUPS)
    if(NOT _groups)
        set(_groups 0)
    endif()
    math(EXPR _groups "${_groups} + 1")
    set_property(TARGET ${target} PROPERTY _ASPIRE_ASSET_GROUPS ${_groups})
    set(_stamp "${CMAKE_CURRENT_BINARY_DIR}/${target}-assets/${_groups}.$<CONFIG>.stamp")
    set(_output "$<TARGET_FILE_DIR:${target}>/${_destination}")

    set(_commands COMMAND "${CMAKE_COMMAND}" -E make_directory "${_output}")
    if(arg_FILES)
        set(_files "")
        foreach(_source IN LISTS _sources)
            if(NOT IS_DIRECTORY "${_source}")
                list(APPEND _files "${_source}")
            endif()
        endforeach()
        list(APPEND _commands COMMAND "${CMAKE_COMMAND}" -E copy_if_different ${_files} "${_output}")
    endif()
    foreach(_source IN LISTS _sources)
        if(IS_DIRECTORY "${_source}")
            cmake_path(GET _source FILENAME _name)
            list(APPEND _commands COMMAND "${CMAKE_COMMAND}" -E copy_directory_if_different "${_source}" "${_output}/${_name}")
        endif()
    endforeach()
    add_custom_command(OUTPUT "${_stamp}"
        ${_commands}
        COMMAND "${CMAKE_COMMAND}" -E touch "${_stamp}"
        DEPENDS ${_inputs}
        COMMENT "Copying ${target}'s assets"
        VERBATIM
    )
    target_sources(${target} PRIVATE "${_stamp}")

    foreach(_source IN LISTS _sources)
        if(IS_DIRECTORY "${_source}")
            install(DIRECTORY "${_source}" DESTINATION "${CMAKE_INSTALL_BINDIR}/${_destination}")
        else()
            install(FILES "${_source}" DESTINATION "${CMAKE_INSTALL_BINDIR}/${_destination}")
        endif()
    endforeach()
endfunction()
