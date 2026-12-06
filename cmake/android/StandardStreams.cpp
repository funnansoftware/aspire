// Added to every Android app's library by aspire_add_executable. Android sends a native app's standard output and
// standard error nowhere, so as the library loads, before SDL_main, point each at a pipe and copy what comes out of it to
// the device log, a line at a time, tagged with the app's name: standard output as information, and standard error as
// warnings, since libraries write diagnostics there too, such as the emulator's OpenGL ES driver. Standard output is
// line buffered, as on a terminal, so each line reaches the log when it's written.
#include <array>
#include <cstddef>
#include <cstdio>
#include <string>

#include <android/log.h>
#include <pthread.h>
#include <unistd.h>

// aspire_add_executable defines it as the app's name.
#ifndef ASPIRE_ANDROID_LOG_TAG
#define ASPIRE_ANDROID_LOG_TAG "aspire"
#endif

namespace
{
    constexpr std::size_t ReadSize = 1024;

    struct Stream
    {
        int pipe{-1};
        android_LogPriority priority{ANDROID_LOG_INFO};
    };

    auto Write(const Stream& stream, const std::string& line) -> void
    {
        __android_log_write(stream.priority, ASPIRE_ANDROID_LOG_TAG, line.c_str());
    }

    // Copies lines from the stream's pipe to the log until the pipe closes, which is when the process exits.
    auto Forward(void* data) -> void*
    {
        const auto& stream = *static_cast<const Stream*>(data);
        std::array<char, ReadSize> buffer{};
        std::string line;

        for (auto read = ::read(stream.pipe, buffer.data(), buffer.size()); read > 0; read = ::read(stream.pipe, buffer.data(), buffer.size()))
        {
            for (std::size_t i = 0; i < static_cast<std::size_t>(read); ++i)
            {
                if (buffer.at(i) == '\n')
                {
                    Write(stream, line);
                    line.clear();
                }
                else
                {
                    line.push_back(buffer.at(i));
                }
            }
        }

        if (!line.empty())
        {
            Write(stream, line);
        }

        return nullptr;
    }

    // Points a standard stream's file descriptor at a pipe that a thread of its own copies to the log. If anything
    // fails, the stream is left as it was.
    auto Redirect(int descriptor, Stream& stream) -> void
    {
        std::array<int, 2> ends{};

        if (::pipe(ends.data()) != 0)
        {
            return;
        }

        const auto [readEnd, writeEnd] = ends;
        stream.pipe = readEnd;

        // Start reading before anything's written, so a pipe nothing reads can't fill up and block the app.
        pthread_t thread{};

        if (::pthread_create(&thread, nullptr, Forward, &stream) != 0)
        {
            ::close(readEnd);
            ::close(writeEnd);
            return;
        }

        ::pthread_detach(thread);

        // If this fails, closing the write end below ends the thread.
        static_cast<void>(::dup2(writeEnd, descriptor));
        ::close(writeEnd);
    }

    [[gnu::constructor]] auto LogStandardStreams() -> void
    {
        static Stream output{.pipe = -1, .priority = ANDROID_LOG_INFO};
        static Stream error{.pipe = -1, .priority = ANDROID_LOG_WARN};

        static_cast<void>(std::setvbuf(stdout, nullptr, _IOLBF, BUFSIZ));
        static_cast<void>(std::setvbuf(stderr, nullptr, _IONBF, 0));
        Redirect(STDOUT_FILENO, output);
        Redirect(STDERR_FILENO, error);
    }
}
