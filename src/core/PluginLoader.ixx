module;

#include <dylib.hpp>

export module aspire.core:pluginloader;

import std;
import :objectfactory;

export namespace aspire::core
{
    /// @brief Loads plugin libraries and lets each register its types with an ObjectFactory.
    ///
    /// A plugin is a shared library named `aspire.plugin*` with a `.dll`, `.so` or `.dylib` extension, as CMake's
    /// aspire_add_plugin() makes. On Android it's named `libaspire.plugin*.so`, since an APK installs only libraries
    /// whose names start with `lib`. It may export two hooks with C linkage, each taking the factory:
    ///
    /// - `OnPluginLoad`, called once the library is loaded, to register its types.
    /// - `OnPluginUnload`, called before the library is unloaded, to unregister every type it registered.
    ///
    /// Plugins are unloaded when the loader is destroyed, last loaded first, so the factory must outlive the loader, and
    /// every object made from a plugin's types must be destroyed before it.
    class PluginLoader
    {
    public:
        /// @param factory The factory plugins register their types with. It must outlive the loader.
        explicit PluginLoader(ObjectFactory& factory) : factory_{&factory}
        {
        }

        ~PluginLoader()
        {
            while (!std::empty(plugins_))
            {
                unload(plugins_.back());
                plugins_.pop_back();
            }
        }

        PluginLoader(const PluginLoader&) = delete;
        auto operator=(const PluginLoader&) -> PluginLoader& = delete;

        PluginLoader(PluginLoader&&) noexcept = delete;
        auto operator=(PluginLoader&&) noexcept -> PluginLoader& = delete;

        /// @brief Loads every plugin in a directory, in order of their paths.
        /// @param x The directory. One that doesn't exist has no plugins.
        auto loadDirectory(const std::filesystem::path& x) -> void
        {
            if (!std::filesystem::is_directory(x))
            {
                return;
            }

            std::vector<std::filesystem::path> paths;

            for (const auto& entry : std::filesystem::directory_iterator(x))
            {
                paths.push_back(entry.path());
            }

            std::ranges::sort(paths);

            for (const auto& path : paths)
            {
                loadLibrary(path);
            }
        }

        /// @brief Loads a plugin and calls its OnPluginLoad hook.
        ///
        /// A library that fails to load, or whose hook throws, is reported on std::cerr and not kept.
        ///
        /// @param x The plugin's path.
        /// @return Whether it was loaded; false for a file that isn't a plugin.
        auto loadLibrary(const std::filesystem::path& x) -> bool
        {
            if (!isPlugin(x))
            {
                return false;
            }

            try
            {
                // dylib's library defines its std::string constructor, not the std::filesystem::path one it declares.
                dylib::library library{x.string()};
                plugins_.reserve(std::size(plugins_) + 1);
                callHook(library, OnLoadName);
                plugins_.push_back(std::move(library));
                return true;
            }
            catch (const std::exception& e)
            {
                std::cerr << "Failed to load plugin " << x.string() << ": " << e.what() << '\n';
                return false;
            }
        }

        /// @brief Reports how many plugins are loaded.
        [[nodiscard]] auto size() const noexcept -> std::size_t
        {
            return std::size(plugins_);
        }

    private:
        using Hook = void(ObjectFactory&);

#ifdef __ANDROID__
        static constexpr std::string_view PluginPrefix = "libaspire.plugin";
#else
        static constexpr std::string_view PluginPrefix = "aspire.plugin";
#endif
        static constexpr const char* OnLoadName = "OnPluginLoad";
        static constexpr const char* OnUnloadName = "OnPluginUnload";

        static auto isPlugin(const std::filesystem::path& x) -> bool
        {
            const auto extension = x.extension();

            return std::filesystem::is_regular_file(x) && x.filename().string().starts_with(PluginPrefix)
                   && (extension == ".dll" || extension == ".so" || extension == ".dylib");
        }

        /// Calls a hook if the plugin exports it; both are optional.
        auto callHook(const dylib::library& library, const char* name) const -> void
        {
            Hook* hook{nullptr};

            try
            {
                hook = library.get_function<Hook>(name);
            }
            catch (const dylib::symbol_not_found&)
            {
                return;
            }

            hook(*factory_);
        }

        auto unload(const dylib::library& library) const noexcept -> void
        {
            try
            {
                callHook(library, OnUnloadName);
            }
            catch (const std::exception& e)
            {
                std::cerr << "Failed to unload plugin: " << e.what() << '\n';
            }
        }

        std::vector<dylib::library> plugins_;
        ObjectFactory* factory_;
    };
}
