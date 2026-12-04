vcpkg_from_github(
    OUT_SOURCE_PATH SOURCE_PATH
    REPO libsdl-org/SDL
    REF "release-${VERSION}"
    SHA512 d815b28f72d60e4d83e31d878bcf2dd52089353637a4ffd0fd094deaafaaa5b5ee797caad9eeb952f6c28a2bbe26253092c294ce1aefbeb92d85469f35229ed1
    HEAD_REF main
    PATCHES
        fix-freebsd.patch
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
        alsa     SDL_ALSA
        dbus     SDL_DBUS
        ibus     SDL_IBUS
        vulkan   SDL_VULKAN
        wayland  SDL_WAYLAND
        x11      SDL_X11
        libusb   SDL_HIDAPI_LIBUSB
)

if (VCPKG_TARGET_IS_EMSCRIPTEN)
    vcpkg_check_features(OUT_FEATURE_OPTIONS EMSCRIPTEN_FEATURE_OPTIONS
        FEATURES
            emscripten-pthreads     SDL_PTHREADS
    )
    vcpkg_list(APPEND FEATURE_OPTIONS "${EMSCRIPTEN_FEATURE_OPTIONS}")
endif()

if ("x11" IN_LIST FEATURES)
    message(WARNING "You will need to install Xorg dependencies to use feature x11:\nsudo apt install libx11-dev libxft-dev libxext-dev\n")
endif()
if ("wayland" IN_LIST FEATURES)
    message(WARNING "You will need to install Wayland dependencies to use feature wayland:\nsudo apt install libwayland-dev libxkbcommon-dev libegl1-mesa-dev\n")
endif()
if ("ibus" IN_LIST FEATURES)
    message(WARNING "You will need to install ibus dependencies to use feature ibus:\nsudo apt install libibus-1.0-dev\n")
endif()

if ("libusb" IN_LIST FEATURES)
    if(VCPKG_LIBRARY_LINKAGE STREQUAL "dynamic")
        vcpkg_list(APPEND FEATURE_OPTIONS "-DSDL_HIDAPI_LIBUSB_SHARED=ON")
    else()
        vcpkg_list(APPEND FEATURE_OPTIONS "-DSDL_HIDAPI_LIBUSB_SHARED=OFF")
    endif()
endif()

# option for not need to show windows
list(APPEND FEATURE_OPTIONS -DSDL_UNIX_CONSOLE_BUILD=ON)
if (VCPKG_TARGET_IS_LINUX AND NOT "x11" IN_LIST FEATURES AND NOT "wayland" IN_LIST FEATURES)
    message(WARNING "The selected features don't allow sdl3 to create windows, which is usually unintentional. You can get windowing support by installing the x11 and/or wayland features.")
endif()

vcpkg_cmake_configure(
    SOURCE_PATH "${SOURCE_PATH}"
    OPTIONS
        ${FEATURE_OPTIONS}
        -DSDL_STATIC=${SDL_STATIC}
        -DSDL_SHARED=${SDL_SHARED}
        -DSDL_FORCE_STATIC_VCRT=${FORCE_STATIC_VCRT}
        -DSDL_LIBC=ON
        # Prevent host-installed Unix libraries from silently changing SDL's capabilities.
        -DSDL_FRIBIDI=OFF
        -DSDL_JACK=OFF
        -DSDL_KMSDRM=OFF
        -DSDL_LIBTHAI=OFF
        -DSDL_LIBUDEV=OFF
        -DSDL_LIBURING=OFF
        -DSDL_PIPEWIRE=OFF
        -DSDL_PULSEAUDIO=OFF
        -DSDL_ROCKCHIP=OFF
        -DSDL_RPI=OFF
        -DSDL_SNDIO=OFF
        -DSDL_WAYLAND_LIBDECOR=OFF
        -DSDL_TEST_LIBRARY=OFF
        -DSDL_TESTS=OFF
        -DSDL_X11_XCURSOR=OFF
        -DSDL_X11_XDBE=OFF
        -DSDL_X11_XFIXES=OFF
        -DSDL_X11_XINPUT=OFF
        -DSDL_X11_XRANDR=OFF
        -DSDL_X11_XSHAPE=OFF
        -DSDL_X11_XSCRNSAVER=OFF
        -DSDL_X11_XSYNC=OFF
        -DSDL_X11_XTEST=OFF
        -DSDL_INSTALL_CMAKEDIR_ROOT=share/${PORT}
        # Specifying the revision skips the need to use git to determine a version
        -DSDL_REVISION=vcpkg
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
