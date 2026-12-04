cmake_minimum_required(VERSION 4.4.2)

# Gradle's entry point. It builds evford for one ABI from the repository's own
# project, which turns on `import std` before it enables C++, so this project
# enables no language of its own. Before that, point CMake at the NDK's std
# module sources, as the Android presets do with a top-level include.
include("${CMAKE_CURRENT_LIST_DIR}/../../../cmake/android-stdlib.cmake")
project(evford-android LANGUAGES NONE)

if(ANDROID_ABI STREQUAL "arm64-v8a")
    set(_evford_triplet arm64-android-sdl)
elseif(ANDROID_ABI STREQUAL "x86_64")
    set(_evford_triplet x64-android-sdl)
else()
    message(FATAL_ERROR "Unsupported evford Android ABI: ${ANDROID_ABI}")
endif()
if(NOT EVFORD_VCPKG_INSTALLED_DIR)
    message(FATAL_ERROR "Build Android through Gradle to install the vcpkg dependencies first.")
endif()

# Gradle's installSdl task installs every vcpkg dependency for each ABI into
# its own root. The NDK's toolchain only looks for packages under its sysroot,
# so add this ABI's root to the paths it searches.
set(_evford_installed "${EVFORD_VCPKG_INSTALLED_DIR}/${_evford_triplet}/${_evford_triplet}")
list(APPEND CMAKE_FIND_ROOT_PATH "${_evford_installed}")
list(APPEND CMAKE_PREFIX_PATH "${_evford_installed}")

# AGP uses RelWithDebInfo for release APKs; vcpkg installs Debug and Release.
set(CMAKE_MAP_IMPORTED_CONFIG_RELWITHDEBINFO Release)
set(CMAKE_MAP_IMPORTED_CONFIG_MINSIZEREL Release)

add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../.." aspire)
