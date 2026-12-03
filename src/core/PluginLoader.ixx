module;

#include <dylib.hpp>

export module aspire.core.pluginloader;
import std;
import aspire.core;

export namespace aspire::core
{
    /// @brief Loads plugin libraries from the specified directory.
    class PluginLoader
    {
    public:
        /// @param x The path to the directory containing plugin libraries.
        /// @throws std::runtime_error if the path does not exist.
        explicit PluginLoader(aspire::core::ObjectFactory& factory) : factory_{&factory}
        {
        }

        ~PluginLoader()
        {
            if (!factory_)
            {
                return;
            }

            for (auto& lib : libraries_)
            {
                if (auto onPluginUnload = lib.get_symbol<void()>("OnPluginUnload"))
                {
                    onPluginUnload(*factory_);
                }
            }
        }

        auto loadDirectory(const std::filesystem::path& x) -> void
        {
            if (!factory_)
            {
                return;
            }

            if (!std::filesystem::exists(x))
            {
                return;
            }

            for (const auto& entry : std::filesystem::directory_iterator(x))
            {
                loadLibrary(entry.path());
            }

            for (auto& lib : libraries_)
            {
                if (auto onPluginLoad = lib.get_symbol<void()>("OnPluginLoad"))
                {
                    onPluginLoad(*factory_);
                }
            }
        }

        auto loadLibrary(const std::filesystem::path& x) -> void
        {
            if (!std::filesystem::is_regular_file(x))
            {
                return;
            }

            if (!x.filename().string().starts_with(pluginPrefix))
            {
                return;
            }

            if (!(x.filename().extension() == ".so" or x.filename().extension() == ".dll" or x.filename().extension() == ".dylib"))
            {
                return;
            }

            try
            {
                libraries_.emplace_back(x.string());
            }
            catch (const std::exception& e)
            {
                std::cerr << "Failed to load plugin: " << e.what() << std::endl;
            }
        }

    private:
        static constexpr std::string_view pluginPrefix = "aspire.plugin";
        std::vector<dylib::library> libraries_;
        aspire::core::ObjectFactory* factory_{nullptr};
    };
}