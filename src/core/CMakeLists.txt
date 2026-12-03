project(aspire-core)

add_library(${PROJECT_NAME})

target_sources(${PROJECT_NAME} PUBLIC
    FILE_SET cxx_modules TYPE CXX_MODULES FILES
        Data.ixx
        Database.ixx
        Engine.ixx
        Event.ixx
        EventJoystick.ixx
        EventKeyboard.ixx
        EventMouse.ixx
        EventUser.ixx
        EventWindow.ixx
        Module.ixx
        Object.ixx
        ObjectFactory.ixx
        Overloaded.ixx
        PluginLoader.ixx
        Property.ixx
        Service.ixx
        Vec2.ixx
)

find_package(nlohmann_json CONFIG REQUIRED)
find_package(nameof CONFIG REQUIRED)
find_package(dylib CONFIG REQUIRED)

target_link_libraries(${PROJECT_NAME} PUBLIC
    nlohmann_json::nlohmann_json
    nameof::nameof
    dylib::dylib
)

if(BUILD_TESTING AND NOT CMAKE_CROSSCOMPILING)
    add_subdirectory(test)
endif()