#pragma once

#include "include/cef_api_hash.h"
#include <dlfcn.h>
#include <filesystem>
#include <string>

// Resolve resources beside the library actually selected by the loader.
inline std::string cef_release_dir()
{
    Dl_info info{};
    if (dladdr(reinterpret_cast<void *>(&cef_api_hash), &info) && info.dli_fname)
        return std::filesystem::path(info.dli_fname).parent_path().string();
    return std::string(CLIENTWEB_CEF_ROOT) + "/Release";
}
