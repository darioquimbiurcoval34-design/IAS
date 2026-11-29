// fflags_lite_native.cpp - native Win32 FFlags Lite GUI.
// No WebView2, no Python runtime, no third-party libraries.
// Build: x86_64-w64-mingw32-g++ -std=c++17 -O2 -Wall -Wextra -mwindows -static fflags_lite_native.cpp -lcomctl32 -lcomdlg32 -lurlmon -lole32 -o FFlagsLite.exe

#include <windows.h>
#include <commctrl.h>
#include <commdlg.h>
#include <urlmon.h>
#include <tlhelp32.h>

#include <algorithm>
#include <atomic>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <cwchar>
#include <fstream>
#include <functional>
#include <limits>
#include <map>
#include <memory>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

#ifndef NT_SUCCESS
#define NT_SUCCESS(status) (((NTSTATUS)(status)) >= 0)
#endif

using NtReadFn = NTSTATUS(NTAPI*)(HANDLE, PVOID, PVOID, SIZE_T, PSIZE_T);
using NtWriteFn = NTSTATUS(NTAPI*)(HANDLE, PVOID, PVOID, SIZE_T, PSIZE_T);

namespace {

constexpr int ID_CONFIG = 101;
constexpr int ID_LOG = 102;
constexpr int ID_FPS = 103;
constexpr int ID_STATUS = 104;
constexpr int ID_BTN_PRESET = 110;
constexpr int ID_BTN_CLEAR = 111;
constexpr int ID_BTN_OPEN = 112;
constexpr int ID_BTN_SAVE = 113;
constexpr int ID_BTN_FPS = 114;
constexpr int ID_CHK_JSON = 115;
constexpr int ID_CHK_LIVE = 116;
constexpr int ID_CHK_ALL = 117;
constexpr int ID_CHK_MERGE = 118;
constexpr int ID_CHK_REFRESH = 119;
constexpr int ID_CHK_FORCE = 120;
constexpr int ID_BTN_APPLY = 121;
constexpr int ID_BTN_JSON = 122;
constexpr int ID_BTN_LIVE = 123;
constexpr int ID_BTN_RVA = 124;

constexpr UINT WM_APP_LOG = WM_APP + 1;
constexpr UINT WM_APP_DONE = WM_APP + 2;

const char* DEFAULT_CONFIG = R"JSON({
  "_preset": "Blox Fruits - gray sky, solid/flat textures, low FX, high FPS",
  "_generated_for": "version-2c6fd5e09aaf4cfa",
  "flags": {
    "FFlagDebugSkyGray": true,
    "FFlagDebugForceAnisoOff": true,
    "FFlagDebugTextureManagerSkipMips": true,
    "FFlagDebugLimitMinTextureResolutionWhenSkipMips": true,
    "DFIntDebugAdditionalNumberOfMipsToSkipForNonAlbedoTextures": 2,
    "FFlagTM2SkipMipsForUnstreamable2": true,
    "FFlagTextureManager2ReduceMipsWatch": true,
    "FFlagRenderClampInvisibleFogColor": true,
    "FFlagRenderConstantFogAtLowQL3": true,
    "FFlagFRMDisableCloudsAtLowQL": true,
    "FFlagDebugRenderTerrainShadow": false,
    "FFlagRenderShadowResolutionScaling": true,
    "FFlagRenderShadowResolutionQualityByRam": true,
    "FFlagFRMUseGlobalParticleCountBudget": true,
    "FFlagFRMUseParticleCountBudget": true,
    "FFlagFRMParticleScalabilityImprovements": true,
    "DFIntFRMParticleBudgetMaxLerp": 25,
    "DFIntFRMGlobalParticleBudgetMaxLerp": 25,
    "DFIntRenderGrassDensityMax": 20,
    "FFlagGrassGPUDensityCull": true,
    "DFIntTaskSchedulerTargetFps": 240,
    "DFIntApplicationFrameRate": 240,
    "FFlagAuroraLimit60HzRenderSim": false,
    "FIntRobloxGuiBlurIntensity": 0,
    "FFlagRenderMeshDecalKeepLod0Only": true,
    "FFlagCreateDecalAsyncEnabled": true
  }
}
)JSON";

const char* EMPTY_CONFIG = "{\n  \"flags\": {}\n}\n";

const char* OFFSET_URLS[] = {
    "https://dev.imtheo.lol/Offsets/FFlags.hpp",
    "https://offsets.imtheo.lol/FFlags.hpp",
    "https://offsets.ntgetwritewatch.workers.dev/FFlags.hpp",
    "https://raw.githubusercontent.com/4anti/Roblox-Fastflag-Manager/main/data/FFlags.hpp",
};

struct PrefixType {
    const char* prefix;
    const char* type;
};

const PrefixType PREFIX_TYPES[] = {
    {"DFFlag", "bool"}, {"SFFlag", "bool"}, {"FFlag", "bool"}, {"GFFlag", "bool"},
    {"DFInt", "int"}, {"SFInt", "int"}, {"FInt", "int"}, {"DFLog", "int"}, {"FLog", "int"},
    {"DFFloat", "float"}, {"SFFloat", "float"}, {"FFloat", "float"},
    {"DFString", "string"}, {"SFString", "string"}, {"FString", "string"},
};

std::string wideToUtf8(const std::wstring& input) {
    if (input.empty()) return {};
    int size = WideCharToMultiByte(CP_UTF8, 0, input.data(), static_cast<int>(input.size()), nullptr, 0, nullptr, nullptr);
    std::string out(static_cast<size_t>(size), '\0');
    WideCharToMultiByte(CP_UTF8, 0, input.data(), static_cast<int>(input.size()), &out[0], size, nullptr, nullptr);
    return out;
}

std::wstring utf8ToWide(const std::string& input) {
    if (input.empty()) return {};
    int size = MultiByteToWideChar(CP_UTF8, 0, input.data(), static_cast<int>(input.size()), nullptr, 0);
    std::wstring out(static_cast<size_t>(size), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, input.data(), static_cast<int>(input.size()), &out[0], size);
    return out;
}

std::string lowerCopy(std::string text) {
    std::transform(text.begin(), text.end(), text.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return text;
}

std::wstring joinPath(const std::wstring& left, const std::wstring& right) {
    if (left.empty()) return right;
    if (left.back() == L'\\') return left + right;
    return left + L"\\" + right;
}

std::wstring parentDirName(const std::wstring& path) {
    size_t slash = path.find_last_of(L"\\/");
    if (slash == std::wstring::npos) return {};
    std::wstring parent = path.substr(0, slash);
    size_t parentSlash = parent.find_last_of(L"\\/");
    if (parentSlash == std::wstring::npos) return parent;
    return parent.substr(parentSlash + 1);
}

bool fileExists(const std::wstring& path) {
    return GetFileAttributesW(path.c_str()) != INVALID_FILE_ATTRIBUTES;
}

bool directoryExists(const std::wstring& path) {
    DWORD attrs = GetFileAttributesW(path.c_str());
    return attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0;
}

std::wstring envVar(const wchar_t* name) {
    DWORD len = GetEnvironmentVariableW(name, nullptr, 0);
    if (!len) return {};
    std::wstring out(len, L'\0');
    GetEnvironmentVariableW(name, &out[0], len);
    if (!out.empty() && out.back() == L'\0') out.pop_back();
    return out;
}

// ---------------------------------------------------------------- JSON

struct JValue {
    enum class Kind { Null, Bool, Number, String, Object, Array };
    Kind kind = Kind::Null;
    bool boolean = false;
    std::string text;
    std::map<std::string, JValue> object;
    std::vector<JValue> array;
};

class JsonParser {
public:
    explicit JsonParser(const std::string& source) : src(source) {}

    JValue parse() {
        skipSpace();
        JValue value = parseValue();
        skipSpace();
        if (pos != src.size()) throw std::runtime_error("trailing JSON data");
        return value;
    }

private:
    const std::string& src;
    size_t pos = 0;

    void skipSpace() {
        while (pos < src.size() && std::isspace(static_cast<unsigned char>(src[pos]))) ++pos;
    }

    char peek() {
        if (pos >= src.size()) throw std::runtime_error("unexpected end of JSON");
        return src[pos];
    }

    void expect(char c) {
        if (pos >= src.size() || src[pos] != c) {
            throw std::runtime_error(std::string("expected '") + c + "' in JSON");
        }
        ++pos;
    }

    JValue parseValue() {
        skipSpace();
        char c = peek();
        if (c == '{') return parseObject();
        if (c == '[') return parseArray();
        if (c == '"') {
            JValue value;
            value.kind = JValue::Kind::String;
            value.text = parseString();
            return value;
        }
        if (src.compare(pos, 4, "true") == 0) {
            pos += 4;
            JValue value;
            value.kind = JValue::Kind::Bool;
            value.boolean = true;
            return value;
        }
        if (src.compare(pos, 5, "false") == 0) {
            pos += 5;
            JValue value;
            value.kind = JValue::Kind::Bool;
            value.boolean = false;
            return value;
        }
        if (src.compare(pos, 4, "null") == 0) {
            pos += 4;
            return JValue{};
        }
        return parseNumber();
    }

    JValue parseObject() {
        expect('{');
        JValue value;
        value.kind = JValue::Kind::Object;
        skipSpace();
        if (pos < src.size() && src[pos] == '}') {
            ++pos;
            return value;
        }
        while (true) {
            skipSpace();
            std::string key = parseString();
            skipSpace();
            expect(':');
            value.object[key] = parseValue();
            skipSpace();
            if (pos < src.size() && src[pos] == ',') {
                ++pos;
                continue;
            }
            expect('}');
            break;
        }
        return value;
    }

    JValue parseArray() {
        expect('[');
        JValue value;
        value.kind = JValue::Kind::Array;
        skipSpace();
        if (pos < src.size() && src[pos] == ']') {
            ++pos;
            return value;
        }
        while (true) {
            value.array.push_back(parseValue());
            skipSpace();
            if (pos < src.size() && src[pos] == ',') {
                ++pos;
                continue;
            }
            expect(']');
            break;
        }
        return value;
    }

    std::string parseString() {
        expect('"');
        std::string out;
        while (pos < src.size()) {
            char c = src[pos++];
            if (c == '"') return out;
            if (c != '\\') {
                out.push_back(c);
                continue;
            }
            if (pos >= src.size()) break;
            char esc = src[pos++];
            switch (esc) {
                case 'n': out.push_back('\n'); break;
                case 'r': out.push_back('\r'); break;
                case 't': out.push_back('\t'); break;
                case 'b': out.push_back('\b'); break;
                case 'f': out.push_back('\f'); break;
                case '"': out.push_back('"'); break;
                case '\\': out.push_back('\\'); break;
                case '/': out.push_back('/'); break;
                default: out.push_back(esc); break;
            }
        }
        throw std::runtime_error("unterminated JSON string");
    }

    JValue parseNumber() {
        size_t start = pos;
        while (pos < src.size()) {
            char c = src[pos];
            if (std::isdigit(static_cast<unsigned char>(c)) || c == '-' || c == '+' || c == '.' || c == 'e' || c == 'E') {
                ++pos;
            } else {
                break;
            }
        }
        if (start == pos) throw std::runtime_error("invalid JSON value");
        JValue value;
        value.kind = JValue::Kind::Number;
        value.text = src.substr(start, pos - start);
        return value;
    }
};

std::string escapeJson(const std::string& input) {
    std::string out;
    out.reserve(input.size() + 2);
    for (unsigned char c : input) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out.push_back(static_cast<char>(c));
                }
        }
    }
    return out;
}

std::string jvalueToString(const JValue& value) {
    switch (value.kind) {
        case JValue::Kind::Bool: return value.boolean ? "True" : "False";
        case JValue::Kind::Number: return value.text;
        case JValue::Kind::String: return value.text;
        default: return {};
    }
}

// ---------------------------------------------------------------- flags

struct Flag {
    enum class Kind { Bool, Int, Float, String };
    std::string name;
    Kind kind = Kind::String;
    bool boolean = false;
    int integer = 0;
    double floating = 0.0;
    std::string text;

    std::string jsonValue() const {
        switch (kind) {
            case Kind::Bool: return boolean ? "true" : "false";
            case Kind::Int: return std::to_string(integer);
            case Kind::Float: {
                std::ostringstream stream;
                stream << floating;
                return stream.str();
            }
            case Kind::String: return text;
        }
        return {};
    }

    std::string robloxValue() const {
        switch (kind) {
            case Kind::Bool: return boolean ? "True" : "False";
            case Kind::Int: return std::to_string(integer);
            case Kind::Float: {
                std::ostringstream stream;
                stream << floating;
                return stream.str();
            }
            case Kind::String: return text;
        }
        return {};
    }
};

std::vector<Flag> flagsFromJson(const std::string& text) {
    JValue root = JsonParser(text).parse();
    const JValue* source = &root;
    auto found = root.object.find("flags");
    if (found != root.object.end() && found->second.kind == JValue::Kind::Object) {
        source = &found->second;
    }
    if (source->kind != JValue::Kind::Object || source->object.empty()) {
        throw std::runtime_error("JSON must contain a non-empty 'flags' object");
    }

    std::vector<Flag> flags;
    for (const auto& item : source->object) {
        if (item.first.empty() || item.first.size() > 160) {
            throw std::runtime_error("invalid flag name: " + item.first);
        }
        Flag flag;
        flag.name = item.first;
        const JValue& value = item.second;
        if (value.kind == JValue::Kind::Bool) {
            flag.kind = Flag::Kind::Bool;
            flag.boolean = value.boolean;
        } else if (value.kind == JValue::Kind::Number) {
            if (value.text.find_first_of(".eE") != std::string::npos) {
                flag.kind = Flag::Kind::Float;
                flag.floating = std::stod(value.text);
            } else {
                flag.kind = Flag::Kind::Int;
                flag.integer = std::stoi(value.text);
            }
        } else if (value.kind == JValue::Kind::String) {
            flag.kind = Flag::Kind::String;
            flag.text = value.text;
        } else {
            flag.kind = Flag::Kind::String;
            flag.text.clear();
        }
        flags.push_back(flag);
    }
    return flags;
}

std::string serializeFlags(const std::vector<Flag>& flags) {
    std::string out = "{\n  \"flags\": {\n";
    for (size_t i = 0; i < flags.size(); ++i) {
        out += "    \"" + escapeJson(flags[i].name) + "\": " + flags[i].jsonValue();
        if (i + 1 < flags.size()) out += ',';
        out += '\n';
    }
    out += "  }\n}\n";
    return out;
}

std::string cleanName(const std::string& name) {
    std::vector<std::string> prefixes;
    for (const auto& item : PREFIX_TYPES) prefixes.push_back(item.prefix);
    std::sort(prefixes.begin(), prefixes.end(), [](const std::string& a, const std::string& b) { return a.size() > b.size(); });
    for (const auto& prefix : prefixes) {
        if (name.compare(0, prefix.size(), prefix) == 0) return name.substr(prefix.size());
    }
    return name;
}

std::string inferType(const std::string& name, Flag::Kind fallback) {
    for (const auto& item : PREFIX_TYPES) {
        if (name.compare(0, std::strlen(item.prefix), item.prefix) == 0) return item.type;
    }
    switch (fallback) {
        case Flag::Kind::Bool: return "bool";
        case Flag::Kind::Int: return "int";
        case Flag::Kind::Float: return "float";
        case Flag::Kind::String: return "string";
    }
    return "string";
}

std::vector<std::string> aliasesFor(const std::string& name) {
    std::string base = cleanName(name);
    std::vector<std::string> out;
    out.push_back(name);
    out.push_back(base);
    for (const auto& item : PREFIX_TYPES) out.push_back(std::string(item.prefix) + base);
    return out;
}

// ---------------------------------------------------------------- offsets + cache

struct Resolved {
    std::string ident;
    uintptr_t rva = 0;
    std::string type;
};

struct OffsetSet {
    std::string sourceVersion;
    std::map<std::string, Resolved> flags;
};

std::wstring cachePath() {
    std::wstring local = envVar(L"LOCALAPPDATA");
    std::wstring base = local.empty() ? joinPath(envVar(L"USERPROFILE"), L".ffm_lite") : joinPath(local, L"ffm_lite");
    CreateDirectoryW(base.c_str(), nullptr);
    return joinPath(base, L"offsets_min.json");
}

std::string readFileUtf8(const std::wstring& path) {
    std::ifstream file(path.c_str(), std::ios::binary);
    if (!file) throw std::runtime_error("cannot read file: " + wideToUtf8(path));
    return std::string(std::istreambuf_iterator<char>(file), std::istreambuf_iterator<char>());
}

void writeFileUtf8(const std::wstring& path, const std::string& data) {
    std::ofstream file(path.c_str(), std::ios::binary | std::ios::trunc);
    if (!file) throw std::runtime_error("cannot write file: " + wideToUtf8(path));
    file.write(data.data(), static_cast<std::streamsize>(data.size()));
    file.flush();
    if (!file) throw std::runtime_error("write failed: " + wideToUtf8(path));
}

OffsetSet parseOffsets(const std::string& body, const std::vector<Flag>& flags) {
    std::string sourceVersion;
    size_t vp = body.find("Roblox Version");
    if (vp == std::string::npos) vp = body.find("ClientVersion");
    if (vp != std::string::npos) {
        size_t version = body.find("version-", vp);
        if (version != std::string::npos && version < vp + 512) {
            size_t end = version + 8;
            while (end < body.size() && (std::isalnum(static_cast<unsigned char>(body[end])) || body[end] == '-')) ++end;
            sourceVersion = body.substr(version, end - version);
        }
    }

    std::map<std::string, uintptr_t> found;
    size_t pos = 0;
    while ((pos = body.find("uintptr_t", pos)) != std::string::npos) {
        pos += 9;
        size_t at = pos;
        while (at < body.size() && std::isspace(static_cast<unsigned char>(body[at]))) ++at;
        size_t nameStart = at;
        while (at < body.size() && (std::isalnum(static_cast<unsigned char>(body[at])) || body[at] == '_')) ++at;
        if (at == nameStart) continue;
        std::string name = body.substr(nameStart, at - nameStart);
        while (at < body.size() && std::isspace(static_cast<unsigned char>(body[at]))) ++at;
        if (at >= body.size() || body[at] != '=') continue;
        ++at;
        while (at < body.size() && std::isspace(static_cast<unsigned char>(body[at]))) ++at;
        if (body.compare(at, 2, "0x") != 0) continue;
        at += 2;
        size_t hexStart = at;
        while (at < body.size() && std::isxdigit(static_cast<unsigned char>(body[at]))) ++at;
        if (at == hexStart) continue;
        try {
            found[name] = static_cast<uintptr_t>(std::stoull(body.substr(hexStart, at - hexStart), nullptr, 16));
        } catch (...) {
            continue;
        }
    }

    if (found.size() < 500) {
        throw std::runtime_error("offset dump parsed only " + std::to_string(found.size()) + " names");
    }

    OffsetSet result;
    result.sourceVersion = sourceVersion;
    for (const Flag& flag : flags) {
        std::string ident;
        for (const auto& alias : aliasesFor(flag.name)) {
            if (found.count(alias)) {
                ident = alias;
                break;
            }
        }
        if (ident.empty()) continue;
        uintptr_t rva = found[ident];
        if (rva < 0x100000 || rva > 0x10000000) continue;
        result.flags[flag.name] = Resolved{ident, rva, inferType(flag.name, flag.kind)};
    }
    return result;
}

std::string serializeOffsetCache(const OffsetSet& set) {
    std::string out = "{\n  \"source_version\": \"" + escapeJson(set.sourceVersion) + "\",\n  \"flags\": {\n";
    size_t index = 0;
    for (const auto& item : set.flags) {
        char rva[32];
        std::snprintf(rva, sizeof(rva), "0x%llX", static_cast<unsigned long long>(item.second.rva));
        out += "    \"" + escapeJson(item.first) + "\": {\"ident\": \"" + escapeJson(item.second.ident) +
               "\", \"rva\": \"" + rva + "\", \"type\": \"" + escapeJson(item.second.type) + "\"}";
        if (++index < set.flags.size()) out += ',';
        out += '\n';
    }
    out += "  }\n}\n";
    return out;
}

OffsetSet readOffsetCache(const std::vector<Flag>& flags, const std::string& runningVersion) {
    OffsetSet empty;
    std::wstring path = cachePath();
    if (!fileExists(path) || runningVersion.empty()) return empty;
    try {
        JValue root = JsonParser(readFileUtf8(path)).parse();
        auto version = root.object.find("source_version");
        if (version == root.object.end() || version->second.text != runningVersion) return empty;
        auto cachedFlags = root.object.find("flags");
        if (cachedFlags == root.object.end() || cachedFlags->second.kind != JValue::Kind::Object) return empty;

        OffsetSet result;
        result.sourceVersion = runningVersion;
        for (const Flag& flag : flags) {
            auto item = cachedFlags->second.object.find(flag.name);
            if (item == cachedFlags->second.object.end() || item->second.kind != JValue::Kind::Object) continue;
            auto rva = item->second.object.find("rva");
            auto ident = item->second.object.find("ident");
            auto type = item->second.object.find("type");
            if (rva == item->second.object.end() || ident == item->second.object.end() || type == item->second.object.end()) continue;
            uintptr_t value = static_cast<uintptr_t>(std::stoull(rva->second.text, nullptr, 0));
            result.flags[flag.name] = Resolved{ident->second.text, value, type->second.text};
        }
        return result;
    } catch (...) {
        return empty;
    }
}

OffsetSet fetchOffsets(const std::vector<Flag>& flags, const std::string& runningVersion, bool refresh, std::function<void(const std::string&)> log) {
    if (!refresh) {
        OffsetSet cached = readOffsetCache(flags, runningVersion);
        if (!cached.flags.empty()) {
            log("[offsets] cache: " + std::to_string(cached.flags.size()) + "/" + std::to_string(flags.size()));
            return cached;
        }
    }

    wchar_t tempDir[MAX_PATH]{};
    GetTempPathW(MAX_PATH, tempDir);
    std::wstring tempFile = joinPath(tempDir, L"fflags_lite_offsets.hpp");

    std::string lastError = "no offset source usable";
    for (const char* url : OFFSET_URLS) {
        DeleteFileW(tempFile.c_str());
        HRESULT hr = URLDownloadToFileW(nullptr, utf8ToWide(url).c_str(), tempFile.c_str(), 0, nullptr);
        if (FAILED(hr)) {
            lastError = std::string("download failed: ") + url;
            continue;
        }
        try {
            std::string body = readFileUtf8(tempFile);
            if (body.empty() || body.size() > 8 * 1024 * 1024) {
                lastError = std::string("bad body size: ") + url;
                continue;
            }
            OffsetSet parsed = parseOffsets(body, flags);
            writeFileUtf8(cachePath(), serializeOffsetCache(parsed));
            log(std::string("[offsets] ") + url + " -> " + std::to_string(parsed.flags.size()) + "/" + std::to_string(flags.size()));
            return parsed;
        } catch (const std::exception& exc) {
            lastError = exc.what();
        }
    }
    throw std::runtime_error(lastError);
}

// ---------------------------------------------------------------- process

struct ClientInfo {
    DWORD pid = 0;
    uintptr_t base = 0;
    std::wstring exePath;
    std::string build;
};

std::vector<DWORD> robloxPids() {
    std::vector<DWORD> pids;
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return pids;
    PROCESSENTRY32W entry{};
    entry.dwSize = sizeof(entry);
    if (Process32FirstW(snap, &entry)) {
        do {
            if (_wcsicmp(entry.szExeFile, L"robloxplayerbeta.exe") == 0) pids.push_back(entry.th32ProcessID);
        } while (Process32NextW(snap, &entry));
    }
    CloseHandle(snap);
    return pids;
}

bool moduleForPid(DWORD pid, uintptr_t& base, std::wstring& path) {
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPMODULE | TH32CS_SNAPMODULE32, pid);
    if (snap == INVALID_HANDLE_VALUE) return false;
    MODULEENTRY32W entry{};
    entry.dwSize = sizeof(entry);
    bool found = false;
    if (Module32FirstW(snap, &entry)) {
        do {
            if (_wcsicmp(entry.szModule, L"robloxplayerbeta.exe") == 0) {
                base = reinterpret_cast<uintptr_t>(entry.modBaseAddr);
                path = entry.szExePath;
                found = true;
                break;
            }
        } while (Module32NextW(snap, &entry));
    }
    CloseHandle(snap);
    if (found) return true;

    HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!process) return false;
    wchar_t buffer[32768]{};
    DWORD size = static_cast<DWORD>(std::size(buffer));
    bool ok = QueryFullProcessImageNameW(process, 0, buffer, &size) != FALSE;
    CloseHandle(process);
    if (ok) {
        path = buffer;
        return true;
    }
    return false;
}

ClientInfo findClient(DWORD preferredPid) {
    std::vector<DWORD> pids = robloxPids();
    if (pids.empty()) throw std::runtime_error("no running RobloxPlayerBeta process found");
    if (preferredPid) {
        if (std::find(pids.begin(), pids.end(), preferredPid) == pids.end()) {
            throw std::runtime_error("pid is not a RobloxPlayerBeta process");
        }
        pids.assign(1, preferredPid);
    }

    for (DWORD pid : pids) {
        ClientInfo info;
        info.pid = pid;
        if (moduleForPid(pid, info.base, info.exePath) && !info.exePath.empty()) {
            info.build = wideToUtf8(parentDirName(info.exePath));
            return info;
        }
    }
    throw std::runtime_error("found Roblox process but could not resolve its image path");
}

HANDLE openProcess(DWORD pid) {
    HANDLE handle = OpenProcess(0x38, FALSE, pid);
    if (!handle) handle = OpenProcess(0x38 | PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!handle) throw std::runtime_error("OpenProcess failed for pid " + std::to_string(pid));
    return handle;
}

std::vector<uint8_t> packValue(const std::string& type, const Flag& flag) {
    std::vector<uint8_t> out;
    if (type == "bool") {
        bool value = flag.kind == Flag::Kind::Bool ? flag.boolean : lowerCopy(flag.text) == "true" || flag.text == "1" || lowerCopy(flag.text) == "yes";
        out.push_back(value ? 1 : 0);
        return out;
    }
    if (type == "int") {
        int value = 0;
        if (flag.kind == Flag::Kind::Int) value = flag.integer;
        else if (flag.kind == Flag::Kind::Float) value = static_cast<int>(flag.floating);
        else value = std::stoi(flag.text);
        uint32_t bits = static_cast<uint32_t>(value);
        for (int i = 0; i < 4; ++i) out.push_back(static_cast<uint8_t>(bits >> (i * 8)));
        return out;
    }
    if (type == "float") {
        float value = 0.0f;
        if (flag.kind == Flag::Kind::Float) value = static_cast<float>(flag.floating);
        else if (flag.kind == Flag::Kind::Int) value = static_cast<float>(flag.integer);
        else value = static_cast<float>(std::stod(flag.text));
        uint32_t bits = 0;
        std::memcpy(&bits, &value, sizeof(bits));
        for (int i = 0; i < 4; ++i) out.push_back(static_cast<uint8_t>(bits >> (i * 8)));
        return out;
    }
    if (type == "string") {
        std::string raw = flag.text;
        if (raw.size() > 15) throw std::runtime_error("string longer than 15 bytes is JSON-only");
        out.assign(32, 0);
        std::memcpy(out.data(), raw.data(), raw.size());
        uint64_t length = raw.size();
        uint64_t capacity = 15;
        std::memcpy(out.data() + 16, &length, sizeof(length));
        std::memcpy(out.data() + 24, &capacity, sizeof(capacity));
        return out;
    }
    throw std::runtime_error("unsupported flag type: " + type);
}

std::string writeMemory(HANDLE process, uintptr_t address, const std::vector<uint8_t>& data) {
    HMODULE ntdll = GetModuleHandleW(L"ntdll.dll");
    FARPROC rawWrite = GetProcAddress(ntdll, "NtWriteVirtualMemory");
    NtWriteFn ntWrite = nullptr;
    if (rawWrite) std::memcpy(&ntWrite, &rawWrite, sizeof(ntWrite));
    SIZE_T written = 0;
    NTSTATUS status = ntWrite ? ntWrite(process, reinterpret_cast<PVOID>(address), const_cast<uint8_t*>(data.data()), data.size(), &written) : -1;
    if (NT_SUCCESS(status) && written == data.size()) return "NtWrite";

    DWORD oldProtect = 0;
    for (DWORD protect : {PAGE_READWRITE, PAGE_EXECUTE_READWRITE}) {
        if (!VirtualProtectEx(process, reinterpret_cast<LPVOID>(address), data.size(), protect, &oldProtect)) continue;
        written = 0;
        BOOL ok = WriteProcessMemory(process, reinterpret_cast<LPVOID>(address), data.data(), data.size(), &written);
        DWORD ignored = 0;
        VirtualProtectEx(process, reinterpret_cast<LPVOID>(address), data.size(), oldProtect, &ignored);
        if (ok && written == data.size()) return "VirtualProtect+WriteProcessMemory";
    }
    throw std::runtime_error("write failed at 0x" + [&] { char buf[32]; std::snprintf(buf, sizeof(buf), "%llX", static_cast<unsigned long long>(address)); return std::string(buf); }());
}

bool readMemory(HANDLE process, uintptr_t address, std::vector<uint8_t>& data) {
    HMODULE ntdll = GetModuleHandleW(L"ntdll.dll");
    FARPROC rawRead = GetProcAddress(ntdll, "NtReadVirtualMemory");
    NtReadFn ntRead = nullptr;
    if (rawRead) std::memcpy(&ntRead, &rawRead, sizeof(ntRead));
    SIZE_T read = 0;
    NTSTATUS status = ntRead ? ntRead(process, reinterpret_cast<PVOID>(address), data.data(), data.size(), &read) : -1;
    return NT_SUCCESS(status) && read == data.size();
}

void applyLive(const std::vector<Flag>& flags, const OffsetSet& offsets, const ClientInfo& client, std::function<void(const std::string&)> log) {
    HANDLE process = openProcess(client.pid);
    int applied = 0;
    int skipped = 0;
    try {
        for (const Flag& flag : flags) {
            auto resolvedIt = offsets.flags.find(flag.name);
            if (resolvedIt == offsets.flags.end()) {
                log("[skip] " + flag.name + ": no RVA");
                ++skipped;
                continue;
            }
            try {
                std::vector<uint8_t> data = packValue(resolvedIt->second.type, flag);
                uintptr_t address = client.base + resolvedIt->second.rva;
                std::string method = writeMemory(process, address, data);
                std::vector<uint8_t> check(data.size());
                if (!readMemory(process, address, check) || check != data) {
                    throw std::runtime_error("readback mismatch");
                }
                char line[512];
                std::snprintf(line, sizeof(line), "[live] %s = %s (%s, %s, 0x%llX)",
                              flag.name.c_str(), flag.robloxValue().c_str(), resolvedIt->second.type.c_str(),
                              method.c_str(), static_cast<unsigned long long>(address));
                log(line);
                ++applied;
            } catch (const std::exception& exc) {
                log("[json-only] " + flag.name + ": " + exc.what());
                ++skipped;
            }
        }
    } catch (...) {
        CloseHandle(process);
        throw;
    }
    CloseHandle(process);
    log("[=] live: " + std::to_string(applied) + " applied, " + std::to_string(skipped) + " skipped");
}

// ---------------------------------------------------------------- JSON disk write

std::vector<std::wstring> versionDirs(bool allVersions, const std::wstring& runningDir, std::function<void(const std::string&)> log) {
    std::wstring local = envVar(L"LOCALAPPDATA");
    std::vector<std::wstring> roots = {
        joinPath(local, L"Roblox\\Versions"),
        joinPath(local, L"Bloxstrap\\Versions"),
        joinPath(local, L"Voidstrap\\RblxVersions"),
        joinPath(local, L"Fishstrap\\Versions"),
        joinPath(local, L"Froststrap\\Versions"),
        joinPath(local, L"Plexity\\Versions"),
    };

    struct Candidate {
        std::wstring path;
        FILETIME time{};
    };
    std::vector<Candidate> candidates;
    for (const std::wstring& root : roots) {
        if (!directoryExists(root)) continue;
        std::wstring pattern = joinPath(root, L"*");
        WIN32_FIND_DATAW data{};
        HANDLE find = FindFirstFileW(pattern.c_str(), &data);
        if (find == INVALID_HANDLE_VALUE) continue;
        do {
            if (data.cFileName[0] == L'.') continue;
            if ((data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) == 0) continue;
            std::wstring dir = joinPath(root, data.cFileName);
            if (fileExists(joinPath(dir, L"RobloxPlayerBeta.exe")) || fileExists(joinPath(dir, L"RobloxPlayer.exe"))) {
                candidates.push_back(Candidate{dir, data.ftLastWriteTime});
            }
        } while (FindNextFileW(find, &data));
        FindClose(find);
    }

    std::sort(candidates.begin(), candidates.end(), [](const Candidate& a, const Candidate& b) {
        return CompareFileTime(&a.time, &b.time) > 0;
    });

    std::vector<std::wstring> out;
    if (!runningDir.empty() && directoryExists(runningDir)) out.push_back(runningDir);
    if (allVersions) {
        for (const auto& item : candidates) {
            if (std::find(out.begin(), out.end(), item.path) == out.end()) out.push_back(item.path);
        }
    } else if (out.empty() && !candidates.empty()) {
        out.push_back(candidates.front().path);
    }
    if (out.empty()) {
        log("[json] no Roblox version directory found");
    }
    return out;
}

std::map<std::string, std::string> existingSettings(const std::wstring& path) {
    std::map<std::string, std::string> out;
    if (!fileExists(path)) return out;
    try {
        JValue root = JsonParser(readFileUtf8(path)).parse();
        if (root.kind != JValue::Kind::Object) return out;
        for (const auto& item : root.object) out[item.first] = jvalueToString(item.second);
    } catch (...) {
        return out;
    }
    return out;
}

std::string serializeSettings(const std::map<std::string, std::string>& values) {
    std::string out = "{\n";
    size_t index = 0;
    for (const auto& item : values) {
        out += "    \"" + escapeJson(item.first) + "\": \"" + escapeJson(item.second) + "\"";
        if (++index < values.size()) out += ',';
        out += '\n';
    }
    out += "}\n";
    return out;
}

void atomicWrite(const std::wstring& path, const std::string& data) {
    std::wstring parent = path.substr(0, path.find_last_of(L'\\'));
    CreateDirectoryW(parent.c_str(), nullptr);
    std::wstring temp = path + L".tmp";
    HANDLE file = CreateFileW(temp.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) throw std::runtime_error("CreateFile failed for " + wideToUtf8(temp));
    DWORD written = 0;
    if (!WriteFile(file, data.data(), static_cast<DWORD>(data.size()), &written, nullptr) || written != data.size()) {
        CloseHandle(file);
        DeleteFileW(temp.c_str());
        throw std::runtime_error("WriteFile failed for " + wideToUtf8(temp));
    }
    FlushFileBuffers(file);
    CloseHandle(file);
    if (!MoveFileExW(temp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING)) {
        DeleteFileW(temp.c_str());
        throw std::runtime_error("MoveFileEx failed for " + wideToUtf8(path));
    }
}

void writeJsonFlags(const std::vector<Flag>& flags, const std::wstring& runningDir, bool allVersions, bool merge, std::function<void(const std::string&)> log) {
    std::vector<std::wstring> dirs = versionDirs(allVersions, runningDir, log);
    if (dirs.empty()) throw std::runtime_error("no Roblox version directory found");

    for (const std::wstring& dir : dirs) {
        std::wstring path = joinPath(joinPath(dir, L"ClientSettings"), L"ClientAppSettings.json");
        std::map<std::string, std::string> payload;
        if (merge) {
            payload = existingSettings(path);
        }
        for (const Flag& flag : flags) payload[flag.name] = flag.robloxValue();
        atomicWrite(path, serializeSettings(payload));

        std::map<std::string, std::string> check = existingSettings(path);
        for (const Flag& flag : flags) {
            auto it = check.find(flag.name);
            if (it == check.end() || it->second != flag.robloxValue()) {
                throw std::runtime_error("JSON readback failed in " + wideToUtf8(path));
            }
        }
        log("[json] " + wideToUtf8(path) + " (" + std::to_string(flags.size()) + " flags)");
    }
}

// ---------------------------------------------------------------- GUI plumbing

HWND g_hwnd = nullptr;
HWND g_config = nullptr;
HWND g_log = nullptr;
HWND g_fps = nullptr;
HWND g_status = nullptr;
std::atomic_bool g_busy{false};

void postLog(const std::string& line) {
    if (!g_hwnd) return;
    auto* heap = new std::string(line);
    if (!PostMessageW(g_hwnd, WM_APP_LOG, 0, reinterpret_cast<LPARAM>(heap))) delete heap;
}

void postDone(const std::string& status) {
    if (!g_hwnd) return;
    auto* heap = new std::string(status);
    if (!PostMessageW(g_hwnd, WM_APP_DONE, 0, reinterpret_cast<LPARAM>(heap))) delete heap;
}

std::string windowTextUtf8(HWND control) {
    int length = GetWindowTextLengthW(control);
    std::wstring buffer(static_cast<size_t>(length) + 1, L'\0');
    GetWindowTextW(control, &buffer[0], length + 1);
    if (!buffer.empty() && buffer.back() == L'\0') buffer.pop_back();
    return wideToUtf8(buffer);
}

void setWindowTextUtf8(HWND control, const std::string& text) {
    SetWindowTextW(control, utf8ToWide(text).c_str());
}

void setButtonsEnabled(bool enabled) {
    const int ids[] = {ID_BTN_PRESET, ID_BTN_CLEAR, ID_BTN_OPEN, ID_BTN_SAVE, ID_BTN_FPS,
                       ID_BTN_APPLY, ID_BTN_JSON, ID_BTN_LIVE, ID_BTN_RVA};
    for (int id : ids) EnableWindow(GetDlgItem(g_hwnd, id), enabled ? TRUE : FALSE);
}

enum class WorkMode { Both, Json, Live, Offsets };

struct WorkParams {
    WorkMode mode;
    std::string config;
    DWORD pid;
    bool jsonEnabled;
    bool liveEnabled;
    bool allVersions;
    bool merge;
    bool refresh;
    bool force;
};

DWORD WINAPI workerThread(LPVOID parameter) {
    std::unique_ptr<WorkParams> params(static_cast<WorkParams*>(parameter));
    auto log = [](const std::string& line) { postLog(line); };
    try {
        std::vector<Flag> flags = flagsFromJson(params->config);
        log("[flags] loaded " + std::to_string(flags.size()));

        std::wstring runningDir;
        ClientInfo client;
        bool haveClient = false;

        if (params->mode == WorkMode::Live || params->mode == WorkMode::Offsets || params->mode == WorkMode::Both) {
            try {
                client = findClient(params->pid);
                haveClient = true;
                runningDir = client.exePath.substr(0, client.exePath.find_last_of(L'\\'));
                log("[process] pid=" + std::to_string(client.pid) + " build=" + client.build);
            } catch (const std::exception& exc) {
                if (params->mode == WorkMode::Live || params->mode == WorkMode::Offsets) throw;
                log(std::string("[process] ") + exc.what() + "; JSON path continues");
            }
        }

        bool jsonRequested = params->mode == WorkMode::Json || (params->mode == WorkMode::Both && params->jsonEnabled);
        bool liveRequested = params->mode == WorkMode::Live || (params->mode == WorkMode::Both && params->liveEnabled);

        if (jsonRequested) {
            writeJsonFlags(flags, runningDir, params->allVersions, params->merge, log);
        }

        if (params->mode == WorkMode::Offsets) {
            OffsetSet offsets = fetchOffsets(flags, haveClient ? client.build : std::string(), true, log);
            std::vector<std::string> missing;
            for (const Flag& flag : flags) {
                if (!offsets.flags.count(flag.name)) missing.push_back(flag.name);
            }
            if (!missing.empty()) {
                std::string line = "[offsets] sin RVA: ";
                for (size_t i = 0; i < missing.size(); ++i) {
                    if (i) line += ", ";
                    line += missing[i];
                }
                log(line);
            }
            postDone("RVAs verificadas");
            return 0;
        }

        if (!liveRequested) {
            postDone("listo");
            return 0;
        }

        if (!haveClient) throw std::runtime_error("no running RobloxPlayerBeta process found");

        OffsetSet offsets = fetchOffsets(flags, client.build, params->refresh, log);
        if (!offsets.sourceVersion.empty() && !client.build.empty() && offsets.sourceVersion != client.build && !params->force) {
            log("[live] omitido: dump " + offsets.sourceVersion + " != build " + client.build + "; JSON quedo aplicado");
            postDone("listo; live omitido por build");
            return 0;
        }
        if (offsets.flags.empty()) {
            log("[live] omitido: ningun flag tiene RVA");
            postDone("listo; live sin RVAs");
            return 0;
        }
        if (!client.base) throw std::runtime_error("could not resolve RobloxPlayerBeta base address");

        applyLive(flags, offsets, client, log);
        postDone("listo");
        return 0;
    } catch (const std::exception& exc) {
        log(std::string("[error] ") + exc.what());
        postDone("error");
        return 1;
    } catch (...) {
        log("[error] unknown failure");
        postDone("error");
        return 1;
    }
}

void startWork(WorkMode mode) {
    if (g_busy.load()) return;
    std::string config;
    try {
        config = windowTextUtf8(g_config);
        std::vector<Flag> flags = flagsFromJson(config);
        if (flags.empty()) throw std::runtime_error("flags object is empty");
    } catch (const std::exception& exc) {
        setWindowTextUtf8(g_status, std::string("JSON invalido: ") + exc.what());
        return;
    }

    wchar_t pidText[64]{};
    GetWindowTextW(g_fps, pidText, 64);
    (void)pidText;

    auto* params = new WorkParams();
    params->mode = mode;
    params->config = config;
    params->pid = 0;
    params->jsonEnabled = IsDlgButtonChecked(g_hwnd, ID_CHK_JSON) == BST_CHECKED;
    params->liveEnabled = IsDlgButtonChecked(g_hwnd, ID_CHK_LIVE) == BST_CHECKED;
    params->allVersions = IsDlgButtonChecked(g_hwnd, ID_CHK_ALL) == BST_CHECKED;
    params->merge = IsDlgButtonChecked(g_hwnd, ID_CHK_MERGE) == BST_CHECKED;
    params->refresh = IsDlgButtonChecked(g_hwnd, ID_CHK_REFRESH) == BST_CHECKED;
    params->force = IsDlgButtonChecked(g_hwnd, ID_CHK_FORCE) == BST_CHECKED;

    g_busy.store(true);
    setButtonsEnabled(false);
    setWindowTextUtf8(g_status, "trabajando...");
    HANDLE thread = CreateThread(nullptr, 0, workerThread, params, 0, nullptr);
    if (!thread) {
        g_busy.store(false);
        setButtonsEnabled(true);
        setWindowTextUtf8(g_status, "No se pudo crear el hilo de trabajo");
        delete params;
    } else {
        CloseHandle(thread);
    }
}

void applyFpsFromUi() {
    try {
        std::vector<Flag> flags = flagsFromJson(windowTextUtf8(g_config));
        wchar_t text[64]{};
        GetWindowTextW(g_fps, text, 64);
        int fps = std::stoi(utf8ToWide(wideToUtf8(std::wstring(text))));
        if (fps < 30 || fps > 500) throw std::runtime_error("FPS fuera de rango");
        bool found = false;
        for (Flag& flag : flags) {
            if (flag.name == "DFIntTaskSchedulerTargetFps" || flag.name == "DFIntApplicationFrameRate") {
                flag.kind = Flag::Kind::Int;
                flag.integer = fps;
                found = true;
            }
        }
        if (!found) {
            Flag fpsFlag;
            fpsFlag.name = "DFIntTaskSchedulerTargetFps";
            fpsFlag.kind = Flag::Kind::Int;
            fpsFlag.integer = fps;
            flags.push_back(fpsFlag);
            Flag appFlag = fpsFlag;
            appFlag.name = "DFIntApplicationFrameRate";
            flags.push_back(appFlag);
        }
        setWindowTextUtf8(g_config, serializeFlags(flags));
        setWindowTextUtf8(g_status, "FPS target = " + std::to_string(fps));
    } catch (const std::exception& exc) {
        setWindowTextUtf8(g_status, std::string("FPS invalido: ") + exc.what());
    }
}

void openJsonDialog() {
    wchar_t filename[MAX_PATH]{};
    OPENFILENAMEW ofn{};
    ofn.lStructSize = sizeof(ofn);
    ofn.hwndOwner = g_hwnd;
    ofn.lpstrFilter = L"JSON\0*.json\0Todos\0*.*\0";
    ofn.lpstrFile = filename;
    ofn.nMaxFile = MAX_PATH;
    ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST;
    if (!GetOpenFileNameW(&ofn)) return;
    try {
        setWindowTextUtf8(g_config, readFileUtf8(filename));
        setWindowTextUtf8(g_status, "abierto: " + wideToUtf8(filename));
    } catch (const std::exception& exc) {
        setWindowTextUtf8(g_status, exc.what());
    }
}

void saveJsonDialog() {
    wchar_t filename[MAX_PATH]{};
    OPENFILENAMEW ofn{};
    ofn.lStructSize = sizeof(ofn);
    ofn.hwndOwner = g_hwnd;
    ofn.lpstrFilter = L"JSON\0*.json\0Todos\0*.*\0";
    ofn.lpstrFile = filename;
    ofn.nMaxFile = MAX_PATH;
    ofn.Flags = OFN_OVERWRITEPROMPT;
    ofn.lpstrDefExt = L"json";
    if (!GetSaveFileNameW(&ofn)) return;
    try {
        std::vector<Flag> flags = flagsFromJson(windowTextUtf8(g_config));
        writeFileUtf8(filename, serializeFlags(flags));
        setWindowTextUtf8(g_status, "guardado: " + wideToUtf8(filename));
    } catch (const std::exception& exc) {
        setWindowTextUtf8(g_status, exc.what());
    }
}

HWND makeControl(HWND parent, const wchar_t* className, const wchar_t* text, DWORD style, int id,
                 int x, int y, int width, int height) {
    return CreateWindowExW(0, className, text, WS_CHILD | WS_VISIBLE | style,
                           x, y, width, height, parent, reinterpret_cast<HMENU>(static_cast<intptr_t>(id)),
                           GetModuleHandleW(nullptr), nullptr);
}

void layoutControls() {
    RECT rect{};
    GetClientRect(g_hwnd, &rect);
    int width = rect.right;
    int height = rect.bottom;
    int configHeight = std::max(180, (height - 160) / 2);
    int logY = 104 + configHeight + 32;
    int logHeight = std::max(90, height - logY - 14);
    MoveWindow(g_config, 10, 104, width - 20, configHeight, TRUE);
    MoveWindow(g_log, 10, logY, width - 20, logHeight, TRUE);
    MoveWindow(g_status, 10, 82, width - 20, 18, TRUE);
}

LRESULT CALLBACK windowProc(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
    switch (message) {
        case WM_CREATE: {
            g_hwnd = hwnd;
            HFONT uiFont = CreateFontW(-12, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
                                       DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                                       DEFAULT_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");
            HFONT monoFont = CreateFontW(-13, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
                                         DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                                         DEFAULT_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Consolas");

            makeControl(hwnd, WC_BUTTONW, L"Cargar preset", BS_PUSHBUTTON, ID_BTN_PRESET, 10, 6, 120, 28);
            makeControl(hwnd, WC_BUTTONW, L"Vaciar", BS_PUSHBUTTON, ID_BTN_CLEAR, 138, 6, 80, 28);
            makeControl(hwnd, WC_BUTTONW, L"Abrir JSON", BS_PUSHBUTTON, ID_BTN_OPEN, 226, 6, 110, 28);
            makeControl(hwnd, WC_BUTTONW, L"Guardar JSON", BS_PUSHBUTTON, ID_BTN_SAVE, 344, 6, 125, 28);
            makeControl(hwnd, WC_STATICW, L"FPS:", SS_LEFT, 0, 480, 10, 36, 30);
            g_fps = makeControl(hwnd, WC_EDITW, L"240", WS_BORDER | ES_AUTOHSCROLL | ES_NUMBER, ID_FPS, 515, 6, 70, 28);
            makeControl(hwnd, WC_BUTTONW, L"Poner FPS", BS_PUSHBUTTON, ID_BTN_FPS, 592, 6, 100, 28);

            makeControl(hwnd, WC_BUTTONW, L"JSON", BS_AUTOCHECKBOX | BS_LEFT, ID_CHK_JSON, 10, 42, 70, 22);
            makeControl(hwnd, WC_BUTTONW, L"Memoria", BS_AUTOCHECKBOX | BS_LEFT, ID_CHK_LIVE, 88, 42, 90, 22);
            makeControl(hwnd, WC_BUTTONW, L"Todas versiones", BS_AUTOCHECKBOX | BS_LEFT, ID_CHK_ALL, 186, 42, 140, 22);
            makeControl(hwnd, WC_BUTTONW, L"Merge", BS_AUTOCHECKBOX | BS_LEFT, ID_CHK_MERGE, 334, 42, 80, 22);
            makeControl(hwnd, WC_BUTTONW, L"Refrescar RVAs", BS_AUTOCHECKBOX | BS_LEFT, ID_CHK_REFRESH, 422, 42, 130, 22);
            makeControl(hwnd, WC_BUTTONW, L"Forzar live", BS_AUTOCHECKBOX | BS_LEFT, ID_CHK_FORCE, 560, 42, 110, 22);

            makeControl(hwnd, WC_BUTTONW, L"Aplicar seleccion", BS_PUSHBUTTON, ID_BTN_APPLY, 10, 70, 150, 26);
            makeControl(hwnd, WC_BUTTONW, L"Solo JSON", BS_PUSHBUTTON, ID_BTN_JSON, 168, 70, 100, 26);
            makeControl(hwnd, WC_BUTTONW, L"Solo memoria", BS_PUSHBUTTON, ID_BTN_LIVE, 276, 70, 120, 26);
            makeControl(hwnd, WC_BUTTONW, L"Verificar RVAs", BS_PUSHBUTTON, ID_BTN_RVA, 404, 70, 130, 26);
            g_status = makeControl(hwnd, WC_STATICW, L"listo", SS_LEFT, ID_STATUS, 545, 72, 300, 22);

            g_config = makeControl(hwnd, WC_EDITW, L"", WS_BORDER | ES_MULTILINE | ES_AUTOVSCROLL | ES_AUTOHSCROLL | WS_VSCROLL | WS_HSCROLL, ID_CONFIG, 10, 104, 900, 220);
            g_log = makeControl(hwnd, WC_EDITW, L"", WS_BORDER | ES_MULTILINE | ES_READONLY | ES_AUTOVSCROLL | WS_VSCROLL, ID_LOG, 10, 356, 900, 180);

            SendMessageW(g_config, WM_SETFONT, reinterpret_cast<WPARAM>(monoFont), TRUE);
            SendMessageW(g_log, WM_SETFONT, reinterpret_cast<WPARAM>(monoFont), TRUE);
            SendMessageW(g_fps, WM_SETFONT, reinterpret_cast<WPARAM>(uiFont), TRUE);

            CheckDlgButton(hwnd, ID_CHK_JSON, BST_CHECKED);
            CheckDlgButton(hwnd, ID_CHK_LIVE, BST_CHECKED);
            CheckDlgButton(hwnd, ID_CHK_MERGE, BST_CHECKED);
            setWindowTextUtf8(g_config, DEFAULT_CONFIG);
            layoutControls();
            return 0;
        }
        case WM_COMMAND: {
            int id = LOWORD(wparam);
            switch (id) {
                case ID_BTN_PRESET: setWindowTextUtf8(g_config, DEFAULT_CONFIG); setWindowTextUtf8(g_status, "preset cargado"); break;
                case ID_BTN_CLEAR: setWindowTextUtf8(g_config, EMPTY_CONFIG); setWindowTextUtf8(g_status, "preset vacio"); break;
                case ID_BTN_OPEN: openJsonDialog(); break;
                case ID_BTN_SAVE: saveJsonDialog(); break;
                case ID_BTN_FPS: applyFpsFromUi(); break;
                case ID_BTN_APPLY: startWork(WorkMode::Both); break;
                case ID_BTN_JSON: startWork(WorkMode::Json); break;
                case ID_BTN_LIVE: startWork(WorkMode::Live); break;
                case ID_BTN_RVA: startWork(WorkMode::Offsets); break;
                default: break;
            }
            return 0;
        }
        case WM_APP_LOG: {
            auto* line = reinterpret_cast<std::string*>(lparam);
            if (line) {
                const std::wstring wide = utf8ToWide(*line);
                SendMessageW(g_log, EM_SETSEL, 0, -1);
                SendMessageW(g_log, EM_SETSEL, -1, -1);
                SendMessageW(g_log, EM_REPLACESEL, FALSE, reinterpret_cast<LPARAM>(wide.c_str()));
                SendMessageW(g_log, EM_REPLACESEL, FALSE, reinterpret_cast<LPARAM>(L"\r\n"));
                delete line;
            }
            return 0;
        }
        case WM_APP_DONE: {
            auto* status = reinterpret_cast<std::string*>(lparam);
            if (status) {
                setWindowTextUtf8(g_status, *status);
                delete status;
            }
            g_busy.store(false);
            setButtonsEnabled(true);
            return 0;
        }
        case WM_SIZE:
            layoutControls();
            return 0;
        case WM_CLOSE:
            DestroyWindow(hwnd);
            return 0;
        case WM_DESTROY:
            PostQuitMessage(0);
            return 0;
        default:
            return DefWindowProcW(hwnd, message, wparam, lparam);
    }
}

int selfTest() {
    wchar_t tempDir[MAX_PATH]{};
    GetTempPathW(MAX_PATH, tempDir);
    std::wstring resultPath = joinPath(tempDir, L"fflags_lite_selftest.txt");
    std::string report;
    bool ok = true;
    auto check = [&](bool condition, const std::string& label) {
        report += std::string(condition ? "PASS " : "FAIL ") + label + "\n";
        if (!condition) ok = false;
    };

    try {
        std::vector<Flag> preset = flagsFromJson(DEFAULT_CONFIG);
        check(preset.size() == 26, "default preset has 26 flags");
        std::vector<Flag> roundTrip = flagsFromJson(serializeFlags(preset));
        check(roundTrip.size() == 26, "serialized preset reparses");

        std::string offsetsBody = "// Roblox Version version-selftest\n";
        for (int i = 0; i < 600; ++i) {
            char line[128]{};
            std::snprintf(line, sizeof(line), "uintptr_t Dummy%d = 0x%llX;\n", i,
                          static_cast<unsigned long long>(0x200000 + i));
            offsetsBody += line;
        }
        offsetsBody += "uintptr_t FFlagDebugSkyGray = 0x123456;\n";
        Flag probeFlag;
        probeFlag.name = "FFlagDebugSkyGray";
        probeFlag.kind = Flag::Kind::Bool;
        probeFlag.boolean = true;
        std::vector<Flag> probe;
        probe.push_back(probeFlag);
        OffsetSet offsets = parseOffsets(offsetsBody, probe);
        auto resolved = offsets.flags.find("FFlagDebugSkyGray");
        check(resolved != offsets.flags.end(), "offset probe resolves");
        if (resolved != offsets.flags.end()) {
            check(resolved->second.rva == 0x123456, "offset probe rva");
            check(resolved->second.type == "bool", "offset probe type");
        }

        Flag boolFlag;
        boolFlag.name = "FFlagDebugSkyGray";
        boolFlag.kind = Flag::Kind::Bool;
        boolFlag.boolean = true;
        check(packValue("bool", boolFlag).size() == 1, "bool payload size");

        Flag intFlag;
        intFlag.name = "DFIntTaskSchedulerTargetFps";
        intFlag.kind = Flag::Kind::Int;
        intFlag.integer = 240;
        std::vector<uint8_t> packed = packValue("int", intFlag);
        check(packed.size() == 4 && packed[0] == 240 && packed[1] == 0, "int payload bytes");
    } catch (const std::exception& exc) {
        report += std::string("FAIL exception: ") + exc.what() + "\n";
        ok = false;
    }

    report += ok ? "SELFTEST_OK\n" : "SELFTEST_FAIL\n";
    writeFileUtf8(resultPath, report);
    return ok ? 0 : 1;
}

}  // namespace

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, PWSTR commandLine, int showCommand) {
    if (commandLine && std::wcsstr(commandLine, L"--selftest")) return selfTest();
    OleInitialize(nullptr);
    INITCOMMONCONTROLSEX controls{};
    controls.dwSize = sizeof(controls);
    controls.dwICC = ICC_STANDARD_CLASSES;
    InitCommonControlsEx(&controls);

    const wchar_t* className = L"FFlagsLiteWindow";
    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = windowProc;
    wc.hInstance = instance;
    wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
    wc.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1);
    wc.lpszClassName = className;
    if (!RegisterClassExW(&wc)) {
        MessageBoxW(nullptr, L"RegisterClassEx failed", L"FFlags Lite", MB_ICONERROR);
        return 1;
    }

    HWND hwnd = CreateWindowExW(0, className, L"FFlags Lite - Blox Fruits FPS",
                                WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT, 980, 680,
                                nullptr, nullptr, instance, nullptr);
    if (!hwnd) {
        MessageBoxW(nullptr, L"CreateWindowEx failed", L"FFlags Lite", MB_ICONERROR);
        return 1;
    }

    ShowWindow(hwnd, showCommand);
    UpdateWindow(hwnd);

    MSG message{};
    while (GetMessageW(&message, nullptr, 0, 0) > 0) {
        TranslateMessage(&message);
        DispatchMessageW(&message);
    }

    OleUninitialize();
    return static_cast<int>(message.wParam);
}
