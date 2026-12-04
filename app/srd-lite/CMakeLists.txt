find_package(SDL3 3.4 CONFIG REQUIRED)

# The game's own code, as a library so the tests can link it.
add_library(srd-lite-game STATIC)
target_sources(srd-lite-game PUBLIC
    FILE_SET cxx_modules TYPE CXX_MODULES FILES
        Character.ixx
        Level.ixx
        ViewWorld.ixx
)
target_link_libraries(srd-lite-game PUBLIC aspire-core aspire-graphics)

aspire_add_executable(srd-lite main.cpp)
target_link_libraries(srd-lite PRIVATE srd-lite-game aspire-parser aspire-sdl SDL3::SDL3)

# The game reads its data, and the one tilesheet it draws, under SDL_GetBasePath().
aspire_add_assets(srd-lite DIRECTORIES config database)
aspire_add_assets(srd-lite
    DESTINATION assets/kenney/1-bit-pack/Tilesheet
    FILES "${CMAKE_SOURCE_DIR}/assets/kenney/1-bit-pack/Tilesheet/colored-transparent.png"
)

if(BUILD_TESTING AND NOT CMAKE_CROSSCOMPILING)
    find_package(GTest CONFIG REQUIRED)
    include(GoogleTest)
    add_executable(srd-lite-test test/Level.test.cpp)
    target_link_libraries(srd-lite-test PRIVATE srd-lite-game GTest::gtest GTest::gtest_main)
    gtest_discover_tests(srd-lite-test)
    add_test(NAME srd-lite-smoke COMMAND srd-lite --frames=3)
    set_tests_properties(srd-lite-smoke PROPERTIES
        ENVIRONMENT "SDL_VIDEO_DRIVER=dummy;SDL_RENDER_DRIVER=software"
        TIMEOUT 10
    )
endif()
