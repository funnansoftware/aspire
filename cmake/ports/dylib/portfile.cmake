# aspire: vcpkg.json drops upstream's `!android` from "supports", because aspire-core links dylib on every platform.
# Upstream dropped Android in dylib 3.0.0: symbols() reads a library's symbol table through dlinfo(RTLD_DI_LINKMAP),
# which Bionic doesn't have. android-get-symbols.patch makes it list no symbols there instead.
vcpkg_from_github(
    OUT_SOURCE_PATH SOURCE_PATH
    REPO martin-olivier/dylib
    REF "v${VERSION}"
    SHA512 9975c202aacc698b0b30cec1d839e31eb4fc60d7ee54fc56a114d5e8905a2ac4757aa97fc580b3b1a3c98bdba1420a49707339a09a646e4e8663ef17fe3cded3
    HEAD_REF main
    PATCHES
        # aspire: upstream 0a8573a (martin-olivier/dylib#89), unreleased after 3.0.1. demangle.cpp calls free()
        # without including <stdlib.h>; Emscripten 7's libc++ headers no longer declare it transitively.
        fix-89_demangle_stdlib.patch
        # aspire: on Android, symbols() lists nothing instead of failing to compile. get_symbol() still finds every
        # name dlsym() can and throws symbol_not_found for the rest, which is all aspire's PluginLoader needs; only
        # lookups by demangled C++ name don't work. Not for upstream, which would want symbols() to work.
        android-get-symbols.patch
)

vcpkg_cmake_configure(
    SOURCE_PATH "${SOURCE_PATH}"
)

vcpkg_cmake_install()

vcpkg_cmake_config_fixup(
    PACKAGE_NAME dylib
    CONFIG_PATH lib/cmake/dylib
)

file(REMOVE_RECURSE "${CURRENT_PACKAGES_DIR}/debug/include")

vcpkg_install_copyright(FILE_LIST "${SOURCE_PATH}/LICENSE")
