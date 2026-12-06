#ifdef __ANDROID__
// SDL's Java activity runs main, as SDL_main, from the app's library.
#include <SDL3/SDL_main.h>
#endif

import std;
import aspire.core;

namespace
{
    // Plugins are in a `plugins` folder next to the executable, in the build tree as in an install. On Android, the APK
    // installs them with the app's own libraries, in the directory AspireActivity names.
    auto PluginDirectory(std::span<char*> arguments) -> std::filesystem::path
    {
#ifdef __ANDROID__
        static_cast<void>(arguments);
        const char* directory = std::getenv("ASPIRE_ANDROID_LIBRARY_DIRECTORY");
        return directory != nullptr ? std::filesystem::path{directory} : std::filesystem::path{};
#else
        const auto executable = std::empty(arguments) ? std::filesystem::path{} : std::filesystem::path{arguments.front()};
        return executable.parent_path() / "plugins";
#endif
    }
}

// NOLINTNEXTLINE(bugprone-exception-escape): only writing the error to std::cerr can throw, and then terminating is right.
auto main(int argc, char** argv) -> int
try
{
    const auto plugins = PluginDirectory(std::span{argv, static_cast<std::size_t>(argc)});

    aspire::core::ObjectFactory factory;
    aspire::core::PluginLoader loader{factory};

    loader.loadDirectory(plugins);
    std::cout << "Loaded " << loader.size() << " plugin(s) from " << plugins.string() << '\n';

    return 0;
}
catch (const std::exception& e)
{
    std::cerr << "Error: " << e.what() << '\n';
    return 1;
}
catch (...)
{
    std::cerr << "Unknown error occurred\n";
    return 1;
}
