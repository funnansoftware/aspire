# Stages an Android app's libraries for its APK: copies LIBRARIES, the app's
# library and any it loads itself, such as plugins, and every shared library
# they need that's in SEARCH_PATH, such as vcpkg's SDL and the NDK's
# libc++_shared.so, to OUTPUT_DIR, and removes anything else there. The
# libraries they need that aren't in SEARCH_PATH, such as libc and liblog, are
# Android's own.
#
#   cmake -DLIBRARIES=<lib.so;...> -DREADELF=<llvm-readelf> -DSEARCH_PATH=<dir;...>
#         -DOUTPUT_DIR=<dir> -P stage-libraries.cmake
cmake_minimum_required(VERSION 4.4)

if(NOT EXISTS "${READELF}")
    message(FATAL_ERROR "Can't read ${LIBRARIES}'s dependencies without llvm-readelf; CMAKE_READELF is \"${READELF}\".")
endif()

file(MAKE_DIRECTORY "${OUTPUT_DIR}")
set(_queue "${LIBRARIES}")
list(REMOVE_ITEM _queue "")
set(_staged "")
while(_queue)
    list(POP_FRONT _queue _library)
    cmake_path(GET _library FILENAME _name)
    if(_name IN_LIST _staged)
        continue()
    endif()
    list(APPEND _staged "${_name}")
    # A link in vcpkg's lib directory is copied as the library it names.
    file(COPY_FILE "${_library}" "${OUTPUT_DIR}/${_name}" ONLY_IF_DIFFERENT)

    # Each NEEDED entry is a line like "0x...1 (NEEDED)  Shared library: [libSDL3.so]".
    execute_process(COMMAND "${READELF}" --dynamic --wide "${_library}"
        OUTPUT_VARIABLE _dynamic ERROR_VARIABLE _error RESULT_VARIABLE _result)
    if(NOT _result EQUAL 0)
        message(FATAL_ERROR "Can't read ${_library}'s dependencies:\n${_error}")
    endif()
    string(REGEX MATCHALL "\\(NEEDED\\)[^\n]*" _needed "${_dynamic}")
    foreach(_entry IN LISTS _needed)
        string(REGEX REPLACE "^.*\\[(.+)\\].*$" "\\1" _entry "${_entry}")
        foreach(_directory IN LISTS SEARCH_PATH)
            if(EXISTS "${_directory}/${_entry}")
                list(APPEND _queue "${_directory}/${_entry}")
                break()
            endif()
        endforeach()
    endforeach()
endwhile()

file(GLOB _existing LIST_DIRECTORIES true "${OUTPUT_DIR}/*")
foreach(_file IN LISTS _existing)
    cmake_path(GET _file FILENAME _name)
    if(NOT _name IN_LIST _staged)
        file(REMOVE_RECURSE "${_file}")
    endif()
endforeach()
