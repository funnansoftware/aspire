import std;
import aspire.core;

auto main() -> int
try
{
    aspire::core::ObjectFactory factory;
    aspire::core::PluginLoader loader{factory};

    loader.loadDirectory("plugins");

    return EXIT_SUCCESS;
}
catch (const std::exception& e)
{
    std::cerr << "Error: " << e.what() << std::endl;
    return EXIT_FAILURE;
}
catch (...)
{
    std::cerr << "Unknown error occurred" << std::endl;
    return EXIT_FAILURE;
}