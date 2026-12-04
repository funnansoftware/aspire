# Installs an APK on the device or emulator adb is connected to, starts its
# activity, and checks the app starts its native main and keeps running. It
# saves the log and a screenshot to OUTPUT_DIR. Exits 77, which CTest reports
# as skipped, when nothing is connected. With LAUNCH, it only installs and
# starts the app, and leaves it running. EMULATOR_ONLY chooses a booted SDK
# emulator and preserves installed app data and existing logcat output.
#
#   cmake -DADB=<adb> -DAPK=<apk> -DPACKAGE=<package> -DACTIVITY=<activity>
#         [-DLAUNCH=ON] [-DEMULATOR_ONLY=ON] [-DSECONDS=10] [-DOUTPUT_DIR=<dir>] -P run-apk.cmake
#
# adb picks the device: set ANDROID_SERIAL when more than one is connected, or
# ADB_SERVER_SOCKET to use another machine's adb server, such as the host's
# from a container (tcp:host.docker.internal:5037).
cmake_minimum_required(VERSION 4.4)

if(NOT SECONDS)
    set(SECONDS 10)
endif()
if(NOT OUTPUT_DIR)
    set(OUTPUT_DIR "${CMAKE_CURRENT_BINARY_DIR}")
endif()
if(NOT ADB OR NOT EXISTS "${ADB}")
    message(FATAL_ERROR "adb wasn't found. Install the Android SDK's platform-tools and set ANDROID_HOME.")
endif()
if(NOT EXISTS "${APK}")
    message(FATAL_ERROR "${APK} doesn't exist. Build it first, with the apk-debug target.")
endif()

# Runs adb, failing with its output if it fails, and returns what it printed.
function(_run_adb out)
    execute_process(COMMAND ${_adb} ${ARGN}
        OUTPUT_VARIABLE _output ERROR_VARIABLE _error RESULT_VARIABLE _result TIMEOUT 120)
    if(NOT _result EQUAL 0)
        message(FATAL_ERROR "adb ${ARGN} failed (${_result}):\n${_output}${_error}")
    endif()
    string(REPLACE "\r" "" _output "${_output}")
    set(${out} "${_output}" PARENT_SCOPE)
endfunction()

# Skip the test when nothing is connected. adb starts its server here if it
# isn't running, unless ADB_SERVER_SOCKET names another machine's.
execute_process(COMMAND "${ADB}" devices
    OUTPUT_VARIABLE _devices ERROR_VARIABLE _error RESULT_VARIABLE _result TIMEOUT 60)
string(REPLACE "\n" ";" _devices "${_devices}")
list(FILTER _devices INCLUDE REGEX "^[^ \t\r]+\tdevice[\t \r]*$")
list(TRANSFORM _devices REPLACE "\tdevice[\t \r]*$" "")
list(LENGTH _devices _device_count)
set(_adb "${ADB}")
if(EMULATOR_ONLY)
    if(NOT _result EQUAL 0)
        message(FATAL_ERROR "adb devices failed: ${_error}")
    endif()
    list(FILTER _devices INCLUDE REGEX "^emulator-[0-9]+$")
    list(SORT _devices COMPARE NATURAL)
    if("$ENV{ANDROID_SERIAL}" IN_LIST _devices)
        list(REMOVE_ITEM _devices "$ENV{ANDROID_SERIAL}")
        list(PREPEND _devices "$ENV{ANDROID_SERIAL}")
    endif()
    foreach(_candidate IN LISTS _devices)
        execute_process(COMMAND "${ADB}" -s "${_candidate}" shell getprop sys.boot_completed
            OUTPUT_VARIABLE _booted OUTPUT_STRIP_TRAILING_WHITESPACE
            ERROR_QUIET RESULT_VARIABLE _result TIMEOUT 5)
        if(_result EQUAL 0 AND _booted STREQUAL "1")
            set(_emulator "${_candidate}")
            break()
        endif()
    endforeach()
    if(NOT _emulator)
        message(FATAL_ERROR "No booted Android emulator is available. Start an emulator in Android Studio's "
            "Device Manager, wait for it to finish booting, then run again.")
    endif()
    message("Using Android emulator ${_emulator}")
    list(APPEND _adb -s "${_emulator}")
elseif(NOT _result EQUAL 0 OR _device_count EQUAL 0)
    string(CONCAT _no_device "No Android device or emulator is connected to adb. Start an emulator from Android "
        "Studio's Device Manager or with `emulator -avd <name>`, or connect a device with USB debugging "
        "on. In the Android devcontainer, run .devcontainer/android/emulator.sh, or set "
        "ADB_SERVER_SOCKET=tcp:host.docker.internal:5037 to use the host's.\n${_error}")
    if(LAUNCH)
        message(FATAL_ERROR "${_no_device}")
    endif()
    message("${APK} wasn't tested. ${_no_device}")
    cmake_language(EXIT 77)
elseif(_device_count GREATER 1 AND NOT DEFINED ENV{ANDROID_SERIAL})
    message(FATAL_ERROR "More than one device is connected to adb. Set ANDROID_SERIAL to the one to run on.")
endif()

_run_adb(_abi shell getprop ro.product.cpu.abi)
_run_adb(_sdk shell getprop ro.build.version.sdk)
string(STRIP "${_abi}" _abi)
string(STRIP "${_sdk}" _sdk)
message("Running ${PACKAGE} on a ${_abi} device, API ${_sdk}")

# A debug APK built somewhere else, such as on the host or in an earlier
# container, was signed with that machine's debug key, and Android won't
# update an app with one signed by another key.
execute_process(COMMAND ${_adb} install -r -t "${APK}"
    OUTPUT_VARIABLE _install ERROR_VARIABLE _install_error RESULT_VARIABLE _result TIMEOUT 120)
string(APPEND _install "${_install_error}")
if(_install MATCHES "INSTALL_FAILED_UPDATE_INCOMPATIBLE")
    if(EMULATOR_ONLY)
        message(FATAL_ERROR "A copy of ${PACKAGE} signed with another key is installed on ${_emulator}. "
            "Use the same signing key or choose an emulator without that app.")
    endif()
    message("The installed ${PACKAGE} was signed with another key, so it's being uninstalled first.")
    _run_adb(_ignored uninstall "${PACKAGE}")
    _run_adb(_install install -r -t "${APK}")
endif()
if(NOT _install MATCHES "Success")
    message(FATAL_ERROR "Installing ${APK} failed:\n${_install}")
endif()

_run_adb(_ignored shell am force-stop "${PACKAGE}")
if(NOT EMULATOR_ONLY)
    _run_adb(_ignored logcat -c)
endif()
_run_adb(_start shell am start -W -n "${PACKAGE}/${ACTIVITY}")
if(NOT _start MATCHES "Status: ok" OR _start MATCHES "Error")
    message(FATAL_ERROR "Starting ${PACKAGE}/${ACTIVITY} failed:\n${_start}")
endif()
if(LAUNCH)
    set(_log_adb adb)
    if(_emulator)
        set(_log_adb "adb -s ${_emulator}")
    endif()
    message("${PACKAGE} is running. See its log with: ${_log_adb} logcat --pid=$(${_log_adb} shell pidof ${PACKAGE})")
    return()
endif()
file(MAKE_DIRECTORY "${OUTPUT_DIR}")

# Note the app's pid as soon as it has started, so its log lines can be told
# from other processes' even when it exits within the first second.
execute_process(COMMAND ${_adb} shell pidof "${PACKAGE}" OUTPUT_VARIABLE _app_pid TIMEOUT 60)
string(STRIP "${_app_pid}" _app_pid)

# It has to stay up the whole time, not only start.
set(_running TRUE)
foreach(_second RANGE 1 ${SECONDS})
    execute_process(COMMAND "${CMAKE_COMMAND}" -E sleep 1)
    execute_process(COMMAND ${_adb} shell pidof "${PACKAGE}" OUTPUT_VARIABLE _pid RESULT_VARIABLE _result TIMEOUT 60)
    string(STRIP "${_pid}" _pid)
    if(NOT _result EQUAL 0 OR _pid STREQUAL "")
        set(_running FALSE)
        break()
    endif()
    if(NOT _app_pid)
        set(_app_pid "${_pid}")
    endif()
endforeach()

execute_process(COMMAND ${_adb} exec-out screencap -p OUTPUT_FILE "${OUTPUT_DIR}/screen.png" TIMEOUT 60)
_run_adb(_log logcat -d -v threadtime)
file(WRITE "${OUTPUT_DIR}/logcat.txt" "${_log}")
_run_adb(_ignored shell am force-stop "${PACKAGE}")

# Check only the app's own lines, when its pid is known: other processes log
# crashes too, more so on a freshly booted emulator. A threadtime line is
# "<date> <time> <pid> <tid> <priority> <tag>: <message>".
set(_app_log "${_log}")
if(_app_pid MATCHES "^[0-9]+$")
    string(REGEX MATCHALL "\n[0-9-]+ [0-9:.]+ +${_app_pid} +[0-9]+ [^\n]*" _app_log "\n${_log}")
endif()

# SDLActivity logs the native main it runs, and when that returns. A library
# that fails to load leaves the activity running an error dialog, not crashed,
# so look for that too.
set(_failures "")
foreach(_marker IN ITEMS "FATAL EXCEPTION" "Fatal signal" "UnsatisfiedLinkError" "dlopen failed"
        "Finished main function" "An error occurred while trying to start the application")
    string(FIND "${_app_log}" "${_marker}" _found)
    if(NOT _found EQUAL -1)
        list(APPEND _failures "'${_marker}'")
    endif()
endforeach()
if(NOT _running)
    list(APPEND _failures "the process exited within ${SECONDS} seconds")
endif()
string(FIND "${_app_log}" "Running main function" _found)
if(_found EQUAL -1)
    list(APPEND _failures "no 'Running main function' from SDLActivity")
endif()

if(_failures)
    list(JOIN _failures ", " _failures)
    message(FATAL_ERROR "${PACKAGE} failed on the device: ${_failures}. See ${OUTPUT_DIR}/logcat.txt.")
endif()
message("${PACKAGE} ran for ${SECONDS} seconds. Its log and a screenshot are in ${OUTPUT_DIR}.")
