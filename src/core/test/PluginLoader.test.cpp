#include <gtest/gtest.h>

import std;
import aspire.core;

TEST(PluginLoader, IgnoresMissingDirectory)
{
    aspire::core::ObjectFactory factory;
    aspire::core::PluginLoader loader{factory};

    loader.loadDirectory(std::filesystem::path{"no such directory"});

    EXPECT_EQ(loader.size(), 0);
}

TEST(PluginLoader, IgnoresFilesThatAreNotPlugins)
{
    const auto path = std::filesystem::temp_directory_path() / "aspire.plugin.not-a-library.txt";
    std::ofstream{path} << "not a library";

    aspire::core::ObjectFactory factory;
    aspire::core::PluginLoader loader{factory};

    EXPECT_FALSE(loader.loadLibrary(path));
    EXPECT_EQ(loader.size(), 0);

    EXPECT_TRUE(std::filesystem::remove(path));
}

TEST(PluginLoader, RejectsLibraryThatFailsToLoad)
{
    // Named like a plugin, but not a library.
    const auto path = std::filesystem::temp_directory_path() / "aspire.plugin.broken.dll";
    std::ofstream{path} << "not a library";

    aspire::core::ObjectFactory factory;
    aspire::core::PluginLoader loader{factory};

    EXPECT_FALSE(loader.loadLibrary(path));
    EXPECT_EQ(loader.size(), 0);

    EXPECT_TRUE(std::filesystem::remove(path));
}

#ifdef ASPIRE_PLUGIN_DEMO_PATH
TEST(PluginLoader, DemoRegistersUntilUnloaded)
{
    constexpr auto greeter = "aspire.plugin.demo.Greeter";
    aspire::core::ObjectFactory factory;

    {
        aspire::core::PluginLoader loader{factory};

        ASSERT_TRUE(loader.loadLibrary(std::filesystem::path{ASPIRE_PLUGIN_DEMO_PATH}));
        EXPECT_EQ(loader.size(), 1);
        EXPECT_NE(factory.create(greeter), nullptr);
    }

    EXPECT_EQ(factory.create(greeter), nullptr);
}

TEST(PluginLoader, LoadsDirectory)
{
    aspire::core::ObjectFactory factory;
    aspire::core::PluginLoader loader{factory};

    loader.loadDirectory(std::filesystem::path{ASPIRE_PLUGIN_DEMO_PATH}.parent_path());

    EXPECT_GE(loader.size(), 1);
    EXPECT_NE(factory.create("aspire.plugin.demo.Greeter"), nullptr);
}
#endif
