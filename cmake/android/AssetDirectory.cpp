// Added to every Android app's library by aspire_add_executable. Before AspireActivity loads the library, it copies the
// app's assets out of the APK into the app's files directory and names that directory in the environment. Make it the
// working directory as the library loads, before SDL_main, so the app reads its assets with relative paths, such as
// those under SDL_GetBasePath(), which is "./" on Android, through std::filesystem and std::ifstream as well as SDL.
#include <cstdlib>

#include <unistd.h>

namespace
{
    [[gnu::constructor]] auto UseAssetDirectory() -> void
    {
        if (const char* directory = std::getenv("ASPIRE_ANDROID_ASSET_DIRECTORY"); directory != nullptr)
        {
            // If it fails, the app reports the assets it can't open.
            static_cast<void>(chdir(directory));
        }
    }
}
