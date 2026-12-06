# The Android presets' toolchain file. It finds the Android SDK, the NDK this
# project uses and a JDK, so the presets work without any environment set up:
# it takes ANDROID_HOME, ANDROID_NDK_HOME and JAVA_HOME when they're set and
# valid, and otherwise looks where Android Studio installs them. It exports
# what it finds for vcpkg, which builds SDL and its Java JAR with them, and for
# cmake/aspire-android.cmake, which passes them on to Gradle. Then it hands over to
# the NDK's own toolchain file.

# Keep aligned with ANDROID_NDK in .devcontainer/android/Dockerfile. The Gradle
# projects that cmake/aspire-android.cmake generates take their ndkVersion from
# the NDK found here.
set(ASPIRE_ANDROID_NDK_VERSION 30.0.16248370)

# Toolchain files run again for every try_compile; say things only once.
macro(_aspire_android_warning text)
    if(NOT CMAKE_IN_TRY_COMPILE)
        message(WARNING "${text}")
    endif()
endmacro()

# The SDK: ANDROID_HOME, the older ANDROID_SDK_ROOT, or Android Studio's default.
if(CMAKE_HOST_APPLE)
    set(_aspire_sdk_default "$ENV{HOME}/Library/Android/sdk")
elseif(CMAKE_HOST_WIN32)
    set(_aspire_sdk_default "$ENV{LOCALAPPDATA}/Android/Sdk")
else()
    set(_aspire_sdk_default "$ENV{HOME}/Android/Sdk")
endif()
set(_aspire_sdk "")
foreach(_aspire_candidate IN ITEMS "$ENV{ANDROID_HOME}" "$ENV{ANDROID_SDK_ROOT}" "${_aspire_sdk_default}")
    if(_aspire_candidate AND IS_DIRECTORY "${_aspire_candidate}/platforms")
        file(TO_CMAKE_PATH "${_aspire_candidate}" _aspire_sdk)
        break()
    endif()
endforeach()
if(NOT _aspire_sdk)
    message(FATAL_ERROR
        "Can't find the Android SDK. Install it with Android Studio, or set ANDROID_HOME to where it is.")
endif()
if(DEFINED ENV{ANDROID_HOME} AND NOT IS_DIRECTORY "$ENV{ANDROID_HOME}/platforms")
    _aspire_android_warning("ANDROID_HOME is $ENV{ANDROID_HOME}, which isn't an Android SDK. Using ${_aspire_sdk}.")
endif()

# The NDK: ANDROID_NDK_HOME, or the version this project uses in the SDK.
set(_aspire_ndk "${_aspire_sdk}/ndk/${ASPIRE_ANDROID_NDK_VERSION}")
if(DEFINED ENV{ANDROID_NDK_HOME})
    if(EXISTS "$ENV{ANDROID_NDK_HOME}/build/cmake/android.toolchain.cmake")
        file(TO_CMAKE_PATH "$ENV{ANDROID_NDK_HOME}" _aspire_ndk)
    else()
        _aspire_android_warning("ANDROID_NDK_HOME is $ENV{ANDROID_NDK_HOME}, which isn't an NDK. Using ${_aspire_ndk}.")
    endif()
endif()
if(NOT EXISTS "${_aspire_ndk}/build/cmake/android.toolchain.cmake")
    message(FATAL_ERROR
        "Can't find NDK ${ASPIRE_ANDROID_NDK_VERSION} in ${_aspire_sdk}. Install it with Android Studio's SDK "
        "Manager, or with: sdkmanager \"ndk;${ASPIRE_ANDROID_NDK_VERSION}\"")
endif()

# The JDK: JAVA_HOME, or the one Android Studio comes with. Without either,
# Gradle and vcpkg use the java on PATH.
if(CMAKE_HOST_APPLE)
    set(_aspire_jdk_default "/Applications/Android Studio.app/Contents/jbr/Contents/Home")
elseif(CMAKE_HOST_WIN32)
    set(_aspire_jdk_default "$ENV{ProgramFiles}/Android/Android Studio/jbr")
else()
    set(_aspire_jdk_default "/opt/android-studio/jbr")
endif()
set(_aspire_jdk "")
foreach(_aspire_candidate IN ITEMS "$ENV{JAVA_HOME}" "${_aspire_jdk_default}")
    if(_aspire_candidate AND (EXISTS "${_aspire_candidate}/bin/java" OR EXISTS "${_aspire_candidate}/bin/java.exe"))
        file(TO_CMAKE_PATH "${_aspire_candidate}" _aspire_jdk)
        break()
    endif()
endforeach()
if(DEFINED ENV{JAVA_HOME} AND NOT EXISTS "$ENV{JAVA_HOME}/bin/java" AND NOT EXISTS "$ENV{JAVA_HOME}/bin/java.exe")
    if(_aspire_jdk)
        _aspire_android_warning("JAVA_HOME is $ENV{JAVA_HOME}, which isn't a JDK. Using ${_aspire_jdk}.")
    else()
        _aspire_android_warning("JAVA_HOME is $ENV{JAVA_HOME}, which isn't a JDK. Using the java on PATH.")
    endif()
endif()

# vcpkg builds host tools, such as scopegpu's shader compilers, for the host triplet, but only searches its tools when
# that triplet is named. Name the one vcpkg picks for this machine by default, as the desktop presets do for theirs.
if(NOT VCPKG_HOST_TRIPLET)
    string(TOLOWER "${CMAKE_HOST_SYSTEM_PROCESSOR}" _aspire_host_processor)
    if(_aspire_host_processor MATCHES "^(arm64|aarch64)$")
        set(_aspire_host_arch arm64)
    else()
        set(_aspire_host_arch x64)
    endif()
    if(CMAKE_HOST_APPLE)
        set(VCPKG_HOST_TRIPLET "${_aspire_host_arch}-osx")
    elseif(CMAKE_HOST_WIN32)
        set(VCPKG_HOST_TRIPLET "${_aspire_host_arch}-windows")
    else()
        set(VCPKG_HOST_TRIPLET "${_aspire_host_arch}-linux")
    endif()
endif()

set(ENV{ANDROID_HOME} "${_aspire_sdk}")
set(ENV{ANDROID_NDK_HOME} "${_aspire_ndk}")
if(_aspire_jdk)
    set(ENV{JAVA_HOME} "${_aspire_jdk}")
else()
    unset(ENV{JAVA_HOME})
endif()

include("${_aspire_ndk}/build/cmake/android.toolchain.cmake")
