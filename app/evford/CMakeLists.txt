find_package(SDL3 3.4 CONFIG REQUIRED)

add_library(evford-world STATIC world.cpp)
target_include_directories(evford-world PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}")
target_compile_features(evford-world PUBLIC cxx_std_23)
set_target_properties(evford-world PROPERTIES POSITION_INDEPENDENT_CODE ON)

aspire_add_executable(evford main.cpp)
target_link_libraries(evford PRIVATE evford-world aspire-core aspire-graphics aspire-sdl SDL3::SDL3)

if(BUILD_TESTING AND NOT CMAKE_CROSSCOMPILING)
    find_package(GTest CONFIG REQUIRED)
    include(GoogleTest)
    add_executable(evford-world-test test/world.test.cpp)
    target_link_libraries(evford-world-test PRIVATE evford-world GTest::gtest GTest::gtest_main)
    gtest_discover_tests(evford-world-test)
    add_test(NAME evford-smoke COMMAND evford --frames=3)
    set_tests_properties(evford-smoke PROPERTIES
        ENVIRONMENT "SDL_VIDEO_DRIVER=dummy;SDL_RENDER_DRIVER=software"
        TIMEOUT 10
    )
endif()
