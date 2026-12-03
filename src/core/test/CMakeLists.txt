project(aspire-core-test)

add_executable(${PROJECT_NAME})

target_sources(${PROJECT_NAME} PRIVATE
    Engine.test.cpp
    Object.test.cpp
    ObjectFactory.test.cpp
    PluginLoader.test.cpp
    Property.test.cpp
    Vec2.test.cpp
)

enable_testing()
    
find_package(GTest CONFIG REQUIRED)
include(GoogleTest)

target_link_libraries(${PROJECT_NAME} PRIVATE
    aspire-core
    GTest::gtest
    GTest::gtest_main
)

gtest_discover_tests(${PROJECT_NAME})

# The demo plugin is added after aspire-core, so name it by generator expression.
if(ASPIRE_PLUGINS_SUPPORTED)
    add_dependencies(${PROJECT_NAME} aspire-plugin-demo)

    target_compile_definitions(${PROJECT_NAME} PRIVATE
        "ASPIRE_PLUGIN_DEMO_PATH=\"$<TARGET_FILE:aspire-plugin-demo>\""
    )
endif()
