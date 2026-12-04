include_guard(GLOBAL)

find_program(CLANG_FORMAT_EXECUTABLE clang-format QUIET)

if(CLANG_FORMAT_EXECUTABLE)
    # Glob the source extensions, not every file. Gradle builds evford's APK
    # inside app/evford/android, and CMake writes new file-API replies there
    # each time it configures, so a glob of every file would never settle and
    # the build would reconfigure forever. Gradle's build and install
    # directories are left out of the formatting, too.
    set(_aspire_format_globs "")
    foreach(_aspire_format_dir IN ITEMS app plugin src)
        foreach(_aspire_format_extension IN ITEMS cpp h hpp hxx ixx)
            list(APPEND _aspire_format_globs "${CMAKE_SOURCE_DIR}/${_aspire_format_dir}/*.${_aspire_format_extension}")
        endforeach()
    endforeach()
    file(GLOB_RECURSE _aspire_format_sources CONFIGURE_DEPENDS ${_aspire_format_globs})

    list(FILTER _aspire_format_sources EXCLUDE REGEX "/app/evford/android/(app/)?(\\.cxx|\\.gradle|build)/")

    add_custom_target(clang-format-check
        COMMAND "${CLANG_FORMAT_EXECUTABLE}" --dry-run -Werror ${_aspire_format_sources}
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
        COMMENT "Checking format of source files..."
        VERBATIM
    )

    add_custom_target(clang-format
        COMMAND "${CLANG_FORMAT_EXECUTABLE}" -i ${_aspire_format_sources}
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
        COMMENT "Formatting source files..."
        VERBATIM
    )
else()
    message(WARNING "clang-format executable not found - clang-format targets will be skipped.")
endif()
