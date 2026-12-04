if(VCPKG_TARGET_IS_LINUX)
    set(system_packages "")
    if("x11" IN_LIST FEATURES)
        list(APPEND system_packages
            libx11-dev libxext-dev libxcursor-dev libxi-dev libxfixes-dev
            libxrandr-dev libxrender-dev libxtst-dev
        )
    endif()
    if("x11-libthai" IN_LIST FEATURES)
        list(APPEND system_packages libthai-dev)
    endif()
    if("x11-xscrnsaver" IN_LIST FEATURES)
        list(APPEND system_packages libxss-dev)
    endif()
    if("wayland" IN_LIST FEATURES)
        list(APPEND system_packages libwayland-dev libxkbcommon-dev libegl-dev)
    endif()
    if("wayland-libdecor" IN_LIST FEATURES)
        list(APPEND system_packages libdecor-0-dev)
    endif()
    if("kmsdrm" IN_LIST FEATURES)
        list(APPEND system_packages libdrm-dev libgbm-dev libegl-dev)
    endif()
    if("sndio" IN_LIST FEATURES)
        list(APPEND system_packages libsndio-dev)
    endif()
    if("udev" IN_LIST FEATURES)
        list(APPEND system_packages libudev-dev)
    endif()
    if("ibus" IN_LIST FEATURES)
        list(APPEND system_packages libibus-1.0-dev)
    endif()
    if(system_packages)
        list(REMOVE_DUPLICATES system_packages)
        list(JOIN system_packages " " system_packages)
        message(STATUS
            "${PORT} currently requires the following development packages from the system package manager.\n"
            "These can be installed on Ubuntu systems via:\n"
            "    sudo apt install ${system_packages}"
        )
    endif()
endif()

vcpkg_from_github(
    OUT_SOURCE_PATH SOURCE_PATH
    REPO libsdl-org/SDL
    REF "release-${VERSION}"
    SHA512 91d24360f561e18ad194620300a32cf741ce026a34849cbd284b4e23cfa72ea50ed7a3fcc783e190751a16897623ae75bd52f492fcffc4865cf1c323a40432b5
    HEAD_REF main
    PATCHES
        fix-freebsd.patch
        libusb-pkgconfig.patch
        require-dependencies.patch
        runtime-loaded-dependencies.patch
        liburing-static.patch
        # aspire: the GPU renderer resizes its backbuffer when the window's pixel size changes, rather than at the
        # next present, so frames drawn while a window's being resized aren't shown at the wrong scale.
        fix-gpu-backbuffer-resize.patch
        # aspire: the GPU renderer uploads texture updates and vertices one after another through buffers it keeps,
        # with texture rows laid out as D3D12 copies from, rather than making buffers for each update and cycling
        # them for each batch of vertices. Text that's resized redraws its glyphs, uploading and flushing once for
        # each, and on D3D12 that made each frame of a window being resized take tens of milliseconds.
        fix-gpu-render-uploads.patch
        # aspire: Metal uploads to a texture from rows and layers as far apart as the transfer says, as Vulkan and
        # D3D12 do and as Metal's own downloads did, rather than as if they were packed to the region's size. The
        # renderer's texture updates and scopegpu's glyphs lay their rows out as D3D12 copies from, 256 bytes apart,
        # and read as packed on Metal, the padding between them was copied as pixels: text came out as diagonal stripes.
        fix-metal-upload-pitch.patch
        # aspire: on Windows, a window being dragged to a new size draws a frame for each size as it's taken, rather
        # than only when the modal loop's timer gets round to it. Each is drawn after SetWindowPos returns and the
        # compositor's next composition, so the window's new size has usually reached the compositor first. Drawn
        # inside SetWindowPos, a frame for a smaller size often got there first, and the window's background, black,
        # showed along the edge it shrank from: the right or bottom when it was dragged from the left or the top. It
        # waits with DwmFlush, which SDL took out of the modal loop's timer after it locked up the compositor under
        # Steam. Here it's called for each size the window's dragged to, about once a composition while it's dragged,
        # and SDL_WINDOWS_LIVE_RESIZE_DWMFLUSH=0 turns it off.
        fix-windows-live-resize.patch
        # aspire: on Windows, SDL_HINT_WINDOWS_ERASE_BACKGROUND_COLOR sets the color SDL erases a window to, rather
        # than black, as SDL_HINT_WINDOWS_ERASE_BACKGROUND_MODE says when. It shows wherever the window's frames don't
        # cover it, as for the rare frame that still reaches the compositor before a window's new size, so an app can
        # have it match what it clears its frames to.
        windows-erase-background-color.patch
        # aspire: D3D12 swapchains stretch a frame shown in a window of another size, rather than pinning it to the
        # top left. While a window's dragged from its left edge, a frame and the window's new size sometimes reach
        # the compositor apart, and pinned, what's along the right edge jumped by the whole step.
        fix-d3d12-swapchain-stretch.patch
        # aspire: on macOS, a press on a window's frame, an edge or the title bar, draws the app's frames from a
        # timer while AppKit tracks it, as a live resize does. A press on an edge starts a live resize, and SDL's
        # timer, only once it's moved, so a window held there without moving froze until it was let go.
        fix-cocoa-press-updates.patch
)

string(COMPARE EQUAL "${VCPKG_LIBRARY_LINKAGE}" "static" SDL_STATIC)
string(COMPARE EQUAL "${VCPKG_LIBRARY_LINKAGE}" "dynamic" SDL_SHARED)
string(COMPARE EQUAL "${VCPKG_CRT_LINKAGE}" "static" FORCE_STATIC_VCRT)

vcpkg_check_features(OUT_FEATURE_OPTIONS FEATURE_OPTIONS
    FEATURES
        alsa             SDL_ALSA
        dbus             SDL_DBUS
        ibus             SDL_IBUS
        jack             SDL_JACK
        kmsdrm           SDL_KMSDRM
        liburing         SDL_LIBURING
        libusb           SDL_HIDAPI_LIBUSB
        pipewire         SDL_PIPEWIRE
        pulseaudio       SDL_PULSEAUDIO
        sndio            SDL_SNDIO
        udev             SDL_LIBUDEV
        vulkan           SDL_VULKAN
        wayland          SDL_WAYLAND
        wayland-libdecor SDL_WAYLAND_LIBDECOR
        x11              SDL_FRIBIDI
        x11              SDL_X11
        x11              SDL_X11_XCURSOR
        x11              SDL_X11_XDBE
        x11              SDL_X11_XFIXES
        x11              SDL_X11_XINPUT
        x11              SDL_X11_XRANDR
        x11              SDL_X11_XSHAPE
        x11              SDL_X11_XSYNC
        x11              SDL_X11_XTEST
        x11-libthai      SDL_LIBTHAI
        x11-xscrnsaver   SDL_X11_XSCRNSAVER
)

if (VCPKG_TARGET_IS_EMSCRIPTEN)
    vcpkg_check_features(OUT_FEATURE_OPTIONS EMSCRIPTEN_FEATURE_OPTIONS
        FEATURES
            emscripten-pthreads     SDL_PTHREADS
    )
    vcpkg_list(APPEND FEATURE_OPTIONS "${EMSCRIPTEN_FEATURE_OPTIONS}")
endif()

if ("macos-keyboard-grab" IN_LIST FEATURES)
    # SDL only disables the system shortcuts in SDL_SetWindowKeyboardGrab() on
    # macOS if SDL_MAC_NO_SANDBOX is defined
    string(APPEND VCPKG_C_FLAGS " -DSDL_MAC_NO_SANDBOX")
    string(APPEND VCPKG_CXX_FLAGS " -DSDL_MAC_NO_SANDBOX")
endif()

# option for not need to show windows
list(APPEND FEATURE_OPTIONS -DSDL_UNIX_CONSOLE_BUILD=ON)
if (VCPKG_TARGET_IS_LINUX AND NOT (
        "x11" IN_LIST FEATURES OR
        "wayland" IN_LIST FEATURES OR
        "kmsdrm" IN_LIST FEATURES
    ))
    message(WARNING "The selected features don't allow sdl3 to create windows, which is usually unintentional. You can get video support by installing the x11, wayland and/or kmsdrm features.")
endif()

vcpkg_cmake_configure(
    SOURCE_PATH "${SOURCE_PATH}"
    OPTIONS
        ${FEATURE_OPTIONS}
        -DSDL_STATIC=${SDL_STATIC}
        -DSDL_SHARED=${SDL_SHARED}
        -DSDL_FORCE_STATIC_VCRT=${FORCE_STATIC_VCRT}
        -DSDL_LIBC=ON
        -DSDL_ROCKCHIP=OFF # Requires a device-specific vendor Mali graphics stack.
        -DSDL_RPI=OFF # Requires the legacy Broadcom bcm_host/brcmegl graphics stack.
        -DSDL_TEST_LIBRARY=OFF
        -DSDL_TESTS=OFF
        -DSDL_INSTALL_CMAKEDIR_ROOT=share/${PORT}
        -DSDL_REVISION=vcpkg # Skip invoking git to determine the revision.
    MAYBE_UNUSED_VARIABLES
        SDL_FORCE_STATIC_VCRT
)

vcpkg_cmake_install()
vcpkg_cmake_config_fixup()

file(REMOVE_RECURSE
    "${CURRENT_PACKAGES_DIR}/debug/include"
    "${CURRENT_PACKAGES_DIR}/debug/share"
)

vcpkg_copy_pdbs()
vcpkg_fixup_pkgconfig()

file(INSTALL "${CMAKE_CURRENT_LIST_DIR}/usage" DESTINATION "${CURRENT_PACKAGES_DIR}/share/${PORT}")
vcpkg_install_copyright(
    FILE_LIST
        "${SOURCE_PATH}/LICENSE.txt"
        "${SOURCE_PATH}/src/hidapi/LICENSE-bsd.txt"
        "${SOURCE_PATH}/src/video/stb_image.h"
        "${SOURCE_PATH}/src/video/yuv2rgb/LICENSE"
        "${SOURCE_PATH}/include/SDL3/SDL_opengles2_gl2.h"
        "${SOURCE_PATH}/include/SDL3/SDL_opengles2_gl2platform.h"
    COMMENT "SDL_opengles2_gl2platform.h is licensed under Apache-2.0; see https://www.apache.org/licenses/LICENSE-2.0."
)
