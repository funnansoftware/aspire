include_guard(GLOBAL)

include(GenerateExportHeader)
include(GNUInstallDirs)

# Whether this platform can load plugins at run time. Emscripten's toolchain reports shared libraries, but loading one
# needs the whole program built as an Emscripten MAIN_MODULE, and dylib doesn't link there.
get_property(_aspire_shared_libs GLOBAL PROPERTY TARGET_SUPPORTS_SHARED_LIBS)

if(_aspire_shared_libs AND NOT EMSCRIPTEN)
    set(ASPIRE_PLUGINS_SUPPORTED ON)

    # A plugin links aspire-core and the std module's library statically, so on Linux every target from here on is
    # built as position-independent code, as vcpkg already builds its static libraries. Include this file before adding
    # any target.
    set(CMAKE_POSITION_INDEPENDENT_CODE ON)
else()
    set(ASPIRE_PLUGINS_SUPPORTED OFF)
endif()

# Where plugins are built and installed. aspire::core::PluginLoader looks for them in a `plugins` folder next to the
# executable that loads them, so keep these beside that executable's own output and install folders. Set either before
# including this file to move them.
if(NOT DEFINED ASPIRE_PLUGIN_OUTPUT_DIRECTORY)
    set(ASPIRE_PLUGIN_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/plugins")
endif()

if(NOT DEFINED ASPIRE_PLUGIN_INSTALL_DIRECTORY)
    set(ASPIRE_PLUGIN_INSTALL_DIRECTORY "${CMAKE_INSTALL_BINDIR}/plugins")
endif()

#[=======================================================================[.rst:
aspire_add_plugin
-----------------

Adds a plugin library that ``aspire::core::PluginLoader`` can load.

.. code-block:: cmake

  aspire_add_plugin(<name> [<source>...])

``<name>`` is the plugin's short name, in lowercase words joined by ``-``. For ``aspire_add_plugin(demo Plugin.cpp)``:

- The target is ``aspire-plugin-demo``. Add more sources or libraries to it as to any other target.
- The file is ``aspire.plugin.demo`` with the platform's library suffix and no ``lib`` prefix, as the loader requires.
  On Android it's ``libaspire.plugin.demo.so``: an APK installs only libraries whose names start with ``lib``.
- The export header is ``<aspire/plugin/demo/Export.hxx>``, private to the plugin, and defines
  ``ASPIRE_PLUGIN_DEMO_EXPORT``. Symbols are hidden unless marked with it, so the loader's hooks must be::

    #include <aspire/plugin/demo/Export.hxx>

    extern "C" ASPIRE_PLUGIN_DEMO_EXPORT auto OnPluginLoad(aspire::core::ObjectFactory& factory) -> void;
    extern "C" ASPIRE_PLUGIN_DEMO_EXPORT auto OnPluginUnload(aspire::core::ObjectFactory& factory) -> void;

The plugin links ``aspire-core``, is built into ``ASPIRE_PLUGIN_OUTPUT_DIRECTORY`` and installed into
``ASPIRE_PLUGIN_INSTALL_DIRECTORY``. Its target is added to the global property ``ASPIRE_PLUGIN_TARGETS``, which an app
added with ``aspire_add_executable(... ANDROID_PLUGINS)`` packages in its APK. Where ``ASPIRE_PLUGINS_SUPPORTED`` is off,
as with Emscripten, no target is added.
#]=======================================================================]
function(aspire_add_plugin name)
    if(NOT name MATCHES "^[a-z0-9]+(-[a-z0-9]+)*$")
        message(FATAL_ERROR "aspire_add_plugin: \"${name}\" is not a plugin name: use lowercase words joined by '-', "
                            "such as \"demo\", which makes aspire-plugin-demo and aspire.plugin.demo.")
    endif()

    if(NOT ASPIRE_PLUGINS_SUPPORTED)
        message(STATUS "Skipping plugin ${name}: ${CMAKE_SYSTEM_NAME} can't load plugins")
        return()
    endif()

    set(_target "aspire-plugin-${name}")
    set(_include "${CMAKE_CURRENT_BINARY_DIR}/${_target}/include")

    # A MODULE library is only ever loaded at run time, never linked against, so it has no import library on Windows.
    add_library(${_target} MODULE ${ARGN})

    target_link_libraries(${_target} PRIVATE
        aspire-core
    )

    generate_export_header(${_target}
        EXPORT_FILE_NAME "${_include}/aspire/plugin/${name}/Export.hxx"
    )

    target_include_directories(${_target} PRIVATE
        "${_include}"
    )

    set_target_properties(${_target} PROPERTIES
        OUTPUT_NAME "aspire.plugin.${name}"
        CXX_VISIBILITY_PRESET hidden
        VISIBILITY_INLINES_HIDDEN ON
        LIBRARY_OUTPUT_DIRECTORY "${ASPIRE_PLUGIN_OUTPUT_DIRECTORY}"
    )

    # Android installs only an APK's libraries named lib*.so, so keep the prefix there.
    if(NOT ANDROID)
        set_target_properties(${_target} PROPERTIES PREFIX "")
    endif()

    set_property(GLOBAL APPEND PROPERTY ASPIRE_PLUGIN_TARGETS ${_target})

    install(TARGETS ${_target}
        LIBRARY DESTINATION "${ASPIRE_PLUGIN_INSTALL_DIRECTORY}"
    )
endfunction()
