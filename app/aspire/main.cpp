import std;
import aspire.core;

// NOLINTNEXTLINE(bugprone-exception-escape): only writing the error to std::cerr can throw, and then terminating is right.
auto main(int argc, char** argv) -> int
try
{
    // Plugins are in a `plugins` folder next to the executable, in the build tree as in an install.
    const auto arguments = std::span{argv, static_cast<std::size_t>(argc)};
    const auto executable = std::empty(arguments) ? std::filesystem::path{} : std::filesystem::path{arguments.front()};
    const auto plugins = executable.parent_path() / "plugins";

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
