project(aspire-exe)

# The executable only loads plugins, so it's not built where they can't be loaded.
if(NOT ASPIRE_PLUGINS_SUPPORTED)
    return()
endif()

if(ANDROID)
    # The APK packages every plugin, in the app's native library directory, where it loads them from. It prints how many
    # it loaded and exits, so its smoke test checks it loaded one.
    find_package(SDL3 3.4 CONFIG REQUIRED)
    aspire_add_executable(${PROJECT_NAME}
        ANDROID_PACKAGE org.aspire.aspire
        ANDROID_LABEL Aspire
        ANDROID_PLUGINS
        ANDROID_EXIT_MESSAGE "Loaded [1-9][0-9]* plugin"
        main.cpp
    )
    target_link_libraries(${PROJECT_NAME} PRIVATE aspire-core SDL3::SDL3)
    return()
endif()

add_executable(${PROJECT_NAME})

target_sources(${PROJECT_NAME} PRIVATE
    main.cpp
)

target_link_libraries(${PROJECT_NAME} PRIVATE
    aspire-core
)

# The executable loads plugins from a `plugins` folder beside it, so build and install it next to that folder.
cmake_path(GET ASPIRE_PLUGIN_OUTPUT_DIRECTORY PARENT_PATH _aspire_runtime_directory)
cmake_path(GET ASPIRE_PLUGIN_INSTALL_DIRECTORY PARENT_PATH _aspire_install_directory)

set_target_properties(${PROJECT_NAME} PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${_aspire_runtime_directory}"
)

install(TARGETS ${PROJECT_NAME}
    RUNTIME DESTINATION "${_aspire_install_directory}"
)
