project(aspire-exe)

# The executable only loads plugins, so it's not built where they can't be loaded.
if(NOT ASPIRE_PLUGINS_SUPPORTED)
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
