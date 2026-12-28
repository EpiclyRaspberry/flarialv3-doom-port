// Native C++17 WAD Chunk Splitter & Plugin Packager for DOOM Flarial V3
// Zero external dependencies; compiles on Windows (MinGW g++) and Linux (g++).
//
// Build:
//   Linux:   g++ -std=c++17 -O2 tools/pack_wad.cpp -o pack_wad
//   Windows: g++ -std=c++17 -O2 tools/pack_wad.cpp -o pack_wad.exe
//
// Usage:
//   pack_wad <DOOM.WAD> <plugin_dir> [--install <flarial_plugins_dir>]

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <string>
#include <vector>

namespace fs = std::filesystem;

static constexpr size_t CHUNK_SIZE = 4u * 1024u * 1024u; // 4 MiB

static uint32_t readLE32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void printUsage(const char *prog) {
    fprintf(stderr,
            "Usage: %s <path/to/DOOM.WAD> <plugin_dir> [--install <dest_dir>]\n\n"
            "Splits any DOOM IWAD/PWAD into <= 4 MiB chunks under <plugin_dir>/assets/wad_<i>.bin,\n"
            "updates <plugin_dir>/meta.json, and optionally copies the plugin to <dest_dir>.\n",
            prog);
}

int main(int argc, char **argv) {
    if (argc < 3) {
        printUsage(argv[0]);
        return 1;
    }

    fs::path wadPath = argv[1];
    fs::path pluginDir = argv[2];
    fs::path installDir;

    for (int i = 3; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--install" && i + 1 < argc) {
            installDir = argv[++i];
        } else if (a == "-h" || a == "--help") {
            printUsage(argv[0]);
            return 0;
        }
    }

    std::ifstream in(wadPath, std::ios::binary);
    if (!in) {
        fprintf(stderr, "Error: cannot open WAD file: %s\n", wadPath.string().c_str());
        return 1;
    }

    uint8_t hdr[12];
    in.read(reinterpret_cast<char *>(hdr), 12);
    if (in.gcount() < 12) {
        fprintf(stderr, "Error: WAD file too small: %s\n", wadPath.string().c_str());
        return 1;
    }
    std::string sig(reinterpret_cast<const char *>(hdr), 4);
    if (sig != "IWAD" && sig != "PWAD") {
        fprintf(stderr, "Error: invalid WAD signature '%s' in %s\n", sig.c_str(), wadPath.string().c_str());
        return 1;
    }
    uint32_t numLumps = readLE32(hdr + 4);
    in.seekg(0, std::ios::end);
    uint64_t totalSize = (uint64_t)in.tellg();
    in.seekg(0, std::ios::beg);

    fs::path assetsDir = pluginDir / "assets";
    std::error_code ec;
    fs::create_directories(assetsDir, ec);

    // Remove stale wad_*.bin chunks
    for (const auto &entry : fs::directory_iterator(assetsDir, ec)) {
        std::string fn = entry.path().filename().string();
        if (fn.rfind("wad_", 0) == 0 && fn.size() > 4 && fn.substr(fn.size() - 4) == ".bin") {
            fs::remove(entry.path(), ec);
        }
    }

    std::vector<uint8_t> buf(CHUNK_SIZE);
    std::vector<std::string> chunkKeys;
    int chunkIdx = 0;
    while (in) {
        in.read(reinterpret_cast<char *>(buf.data()), (std::streamsize)CHUNK_SIZE);
        std::streamsize got = in.gcount();
        if (got <= 0) break;
        std::string key = "wad_" + std::to_string(chunkIdx);
        fs::path outPath = assetsDir / (key + ".bin");
        std::ofstream out(outPath, std::ios::binary);
        if (!out) {
            fprintf(stderr, "Error: cannot write chunk: %s\n", outPath.string().c_str());
            return 1;
        }
        out.write(reinterpret_cast<const char *>(buf.data()), got);
        chunkKeys.push_back(key);
        chunkIdx++;
    }

    fprintf(stderr, "Packed %s (%s, %u lumps, %llu bytes) into %d chunks in %s\n",
            wadPath.filename().string().c_str(), sig.c_str(), numLumps,
            (unsigned long long)totalSize, chunkIdx, assetsDir.string().c_str());

    // Write updated meta.json preserving tables + new wad_* resources
    fs::path metaPath = pluginDir / "meta.json";
    std::ofstream mf(metaPath, std::ios::binary);
    if (!mf) {
        fprintf(stderr, "Error: cannot write %s\n", metaPath.string().c_str());
        return 1;
    }
    mf << "{\n"
       << "    \"id\": \"doom.v3\",\n"
       << "    \"pluginName\": \"DOOM\",\n"
       << "    \"pluginVersion\": \"1.0.0\",\n"
       << "    \"pluginAuthor\": \"Raspberry\",\n"
       << "    \"pluginDescription\": \"Full pure-AngelScript DOOM engine port for Flarial V3 (DX11 & DX12).\",\n"
       << "    \"description\": \"description.md\",\n"
       << "    \"resources\": {\n"
       << "        \"tables\": \"assets/tables.bin\"";
    for (const auto &k : chunkKeys) {
        mf << ",\n        \"" << k << "\": \"assets/" << k << ".bin\"";
    }
    mf << "\n    }\n}\n";
    mf.close();
    fprintf(stderr, "Updated %s (%zu resource entries)\n", metaPath.string().c_str(), chunkKeys.size() + 1);

    if (!installDir.empty()) {
        fs::remove_all(installDir, ec);
        fs::create_directories(installDir.parent_path(), ec);
        fs::copy(pluginDir, installDir, fs::copy_options::recursive | fs::copy_options::overwrite_existing, ec);
        if (ec) {
            fprintf(stderr, "Error copying plugin to %s: %s\n", installDir.string().c_str(), ec.message().c_str());
            return 1;
        }
        fprintf(stderr, "Installed plugin to %s\n", installDir.string().c_str());
    }

    return 0;
}
