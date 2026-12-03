#include <aspire/plugin/demo/Export.hxx>
#include <nameof.hpp>

import std;
import aspire.core;

namespace
{
    /// @brief The object this plugin lets the factory make.
    class Greeter : public aspire::core::Object
    {
    };

    constexpr std::string_view GreeterName = "aspire.plugin.demo.Greeter";
}

/// @brief Called by aspire::core::PluginLoader once the library is loaded, to register the plugin's types.
/// @param factory The factory to register with.
extern "C" ASPIRE_PLUGIN_DEMO_EXPORT auto OnPluginLoad(aspire::core::ObjectFactory& factory) -> void
{
    factory.registerObject<Greeter>(GreeterName);
    std::cout << "aspire.plugin.demo loaded\n";
}

/// @brief Called by aspire::core::PluginLoader before the library is unloaded, to unregister what OnPluginLoad
/// registered.
/// @param factory The factory OnPluginLoad registered with.
extern "C" ASPIRE_PLUGIN_DEMO_EXPORT auto OnPluginUnload(aspire::core::ObjectFactory& factory) -> void
{
    factory.unregisterObject<Greeter>(GreeterName);
    std::cout << "aspire.plugin.demo unloaded\n";
}
