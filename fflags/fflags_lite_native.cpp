// C++17 / Win32 x64 / native dark-console GUI / no WebView2
#include <windows.h>
#include <commctrl.h>
#include <shellapi.h>
#include <tlhelp32.h>
#include <shlobj.h>
#include <urlmon.h>
#include <algorithm>
#include <atomic>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <sstream>
#include <string>
#include <thread>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

namespace fs = std::filesystem;
namespace {

constexpr int ID_INJECT = 2001;
constexpr int ID_LOG = 2002;
constexpr int ID_TIMER = 2003;
constexpr UINT WM_LOG = WM_APP + 1;
constexpr UINT WM_DONE = WM_APP + 2;

constexpr int WIN_W = 920;
constexpr int WIN_H = 560;

struct Rgb { unsigned char r, g, b; };
constexpr Rgb kBg{10, 11, 15};
constexpr Rgb kTop{18, 20, 27};
constexpr Rgb kPanel{14, 16, 22};
constexpr Rgb kLine{42, 47, 61};
constexpr Rgb kText{231, 236, 245};
constexpr Rgb kMuted{132, 143, 164};
constexpr Rgb kAccent{255, 69, 133};
constexpr Rgb kAccent2{124, 92, 255};
constexpr Rgb kGood{65, 220, 145};
COLORREF cref(Rgb c) { return RGB(c.r, c.g, c.b); }

static const char* kPresetJson = R"JSON({
  "DFIntCSGLevelOfDetailSwitchingDistance": "100",
  "DFIntCSGLevelOfDetailSwitchingDistanceL12": "200",
  "DFIntCSGLevelOfDetailSwitchingDistanceL23": "300",
  "DFIntCSGLevelOfDetailSwitchingDistanceL34": "400",
  "FFlagHandleAltEnterFullscreenManually": "True",
  "FIntDebugForceMSAASamples": "1",
  "DFFlagDisableDPIScale": "True",
  "FFlagDebugGraphicsPreferD3D11": "True",
  "FFlagDebugGraphicsPreferVulkan": "False",
  "FFlagDebugGraphicsPreferOpenGL": "False",
  "FFlagDebugSkyGray": "True",
  "DFFlagDebugPauseVoxelizer": "True",
  "DFIntDebugFRMQualityLevelOverride": "1",
  "FIntFRMMaxGrassDistance": "0",
  "FIntFRMMinGrassDistance": "0",
  "FIntGrassMovementReducedMotionFactor": "0"
}
)JSON";

static const char* kAllowedJsonFlags[] = {
    "DFIntCSGLevelOfDetailSwitchingDistance",
    "DFIntCSGLevelOfDetailSwitchingDistanceL12",
    "DFIntCSGLevelOfDetailSwitchingDistanceL23",
    "DFIntCSGLevelOfDetailSwitchingDistanceL34",
    "FFlagHandleAltEnterFullscreenManually",
    "DFFlagTextureQualityOverrideEnabled",
    "DFIntTextureQualityOverride",
    "FIntDebugForceMSAASamples",
    "DFFlagDisableDPIScale",
    "FFlagDebugGraphicsPreferD3D11",
    "FFlagDebugSkyGray",
    "DFFlagDebugPauseVoxelizer",
    "DFIntDebugFRMQualityLevelOverride",
    "FIntFRMMaxGrassDistance",
    "FIntFRMMinGrassDistance",
    "FFlagDebugGraphicsPreferVulkan",
    "FFlagDebugGraphicsPreferOpenGL",
    "FIntGrassMovementReducedMotionFactor"
};

struct LiveFlag {
    const char* name;
    const char* type;
    int value;
};

// Not allowlisted for ClientAppSettings.json, so they live only in memory.
static const LiveFlag kLiveFlags[] = {
    {"FFlagGameBasicSettingsFramerateCap5",      "bool", 0},
    {"FFlagApplicationFrameRateClampToDisplay",  "bool", 0},
    {"FFlagMovePrerender",                       "bool", 1},
    {"FFlagMovePrerenderV2",                     "bool", 1},
    {"FFlagDebugCheckRenderThreading",           "bool", 1},
    {"FFlagDebugForceFSMCPULightCulling",        "bool", 1},
    {"FFlagDebugGraphicsDisableDirect3D11",      "bool", 0},
    {"DFIntTaskSchedulerTargetFps",              "int",  9999},
    {"DFIntApplicationFrameRate",                "int",  9999},
    {"FIntTaskSchedulerThreadMin",               "int",  2400},
};

std::string lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) { return (char)std::tolower(c); });
    return s;
}

std::string trim(const std::string& s) {
    size_t a = s.find_first_not_of(" \t\r\n");
    if (a == std::string::npos) return "";
    size_t b = s.find_last_not_of(" \t\r\n");
    return s.substr(a, b - a + 1);
}

std::wstring utf8ToWide(const std::string& s) {
    if (s.empty()) return L"";
    int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), (int)s.size(), nullptr, 0);
    std::wstring out((size_t)n, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.c_str(), (int)s.size(), out.data(), n);
    return out;
}

std::string wideToUtf8(const std::wstring& s) {
    if (s.empty()) return "";
    int n = WideCharToMultiByte(CP_UTF8, 0, s.c_str(), (int)s.size(), nullptr, 0, nullptr, nullptr);
    std::string out((size_t)n, '\0');
    WideCharToMultiByte(CP_UTF8, 0, s.c_str(), (int)s.size(), out.data(), n, nullptr, nullptr);
    return out;
}

bool fileExistsW(const std::wstring& p) {
    DWORD a = GetFileAttributesW(p.c_str());
    return a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY);
}

bool dirExistsW(const std::wstring& p) {
    DWORD a = GetFileAttributesW(p.c_str());
    return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY);
}

std::wstring localAppData() {
    wchar_t buf[MAX_PATH]{};
    if (SHGetFolderPathW(nullptr, CSIDL_LOCAL_APPDATA, nullptr, 0, buf) == S_OK) return buf;
    DWORD n = GetEnvironmentVariableW(L"LOCALAPPDATA", buf, MAX_PATH);
    return n ? std::wstring(buf, n) : L"";
}

std::wstring exeDir() {
    wchar_t buf[MAX_PATH]{};
    DWORD n = GetModuleFileNameW(nullptr, buf, MAX_PATH);
    if (!n) return L"";
    return fs::path(std::wstring(buf, n)).parent_path().wstring();
}

std::string jsonEscape(const std::string& s) {
    std::string out;
    for (unsigned char c : s) {
        switch (c) {
        case '\\': out += "\\\\"; break;
        case '"': out += "\\\""; break;
        case '\n': out += "\\n"; break;
        case '\r': out += "\\r"; break;
        case '\t': out += "\\t"; break;
        default:
            if (c < 0x20) {
                char t[8]; std::snprintf(t, sizeof(t), "\\u%04x", c); out += t;
            } else out += (char)c;
        }
    }
    return out;
}

bool jsonDecodeString(const std::string& s, std::string& out) {
    size_t i = 0;
    while (i < s.size() && std::isspace((unsigned char)s[i])) i++;
    if (i >= s.size() || s[i] != '"') return false;
    i++;
    out.clear();
    while (i < s.size()) {
        unsigned char c = (unsigned char)s[i++];
        if (c == '"') return true;
        if (c != '\\') { out += (char)c; continue; }
        if (i >= s.size()) return false;
        char e = s[i++];
        switch (e) {
        case '"': out += '"'; break;
        case '\\': out += '\\'; break;
        case '/': out += '/'; break;
        case 'b': out += '\b'; break;
        case 'f': out += '\f'; break;
        case 'n': out += '\n'; break;
        case 'r': out += '\r'; break;
        case 't': out += '\t'; break;
        default: return false;
        }
    }
    return false;
}

struct Flag { std::string name; std::string value; };

std::vector<Flag> parseFlags(const std::string& text) {
    std::vector<Flag> flags;
    size_t pos = 0;
    while (pos < text.size()) {
        size_t q1 = text.find('"', pos);
        if (q1 == std::string::npos) break;
        size_t q2 = q1 + 1;
        bool esc = false;
        while (q2 < text.size()) {
            char c = text[q2++];
            if (esc) { esc = false; continue; }
            if (c == '\\') { esc = true; continue; }
            if (c == '"') break;
        }
        std::string rawName = text.substr(q1, q2 - q1);
        std::string name;
        if (!jsonDecodeString(rawName, name)) { pos = q2; continue; }

        size_t colon = text.find(':', q2);
        if (colon == std::string::npos) break;
        size_t v = colon + 1;
        while (v < text.size() && std::isspace((unsigned char)text[v])) v++;
        if (v >= text.size()) break;

        std::string rawValue;
        if (text[v] == '"') {
            bool e = false;
            size_t i = v + 1;
            for (; i < text.size(); i++) {
                char c = text[i];
                if (e) { e = false; continue; }
                if (c == '\\') { e = true; continue; }
                if (c == '"') { i++; break; }
            }
            rawValue = text.substr(v, i - v);
        } else {
            size_t i = v;
            while (i < text.size() && text[i] != ',' && text[i] != '}' && text[i] != '\n' && text[i] != '\r') i++;
            rawValue = trim(text.substr(v, i - v));
        }
        std::string value;
        if (!rawValue.empty() && rawValue[0] == '"') jsonDecodeString(rawValue, value);
        else value = trim(rawValue);
        if (!name.empty() && !value.empty()) flags.push_back({name, value});
        pos = v + rawValue.size();
    }
    return flags;
}

std::string readTextFile(const std::wstring& path) {
    std::ifstream in(fs::path(path), std::ios::binary);
    if (!in) return "";
    return std::string((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
}

std::vector<Flag> loadPreset(bool& embedded) {
    std::wstring path = exeDir() + L"\\fflags_bloxfruits_fps.json";
    std::string body = readTextFile(path);
    if (body.find("DFIntCSGLevelOfDetailSwitchingDistance") != std::string::npos) {
        embedded = false;
        return parseFlags(body);
    }
    embedded = true;
    return parseFlags(kPresetJson);
}

std::string robloxValue(const Flag& f) {
    std::string v = trim(f.value);
    std::string lowerV = lower(v);
    std::string prefix;
    for (const char* p : {"DFFlag", "SFFlag", "FFlag", "GFFlag"}) if (f.name.rfind(p, 0) == 0) prefix = p;
    if (!prefix.empty()) return lowerV == "true" || lowerV == "yes" || v == "1" ? "\"True\"" : "\"False\"";
    return "\"" + jsonEscape(v) + "\"";
}

std::string dumpVersion(const std::string& text) {
    const std::string needle = "ClientVersion = \"";
    size_t p = text.find(needle);
    if (p == std::string::npos) return "";
    p += needle.size();
    size_t e = text.find('"', p);
    return e == std::string::npos ? "" : text.substr(p, e - p);
}

std::string stripPrefix(const std::string& name) {
    for (const char* p : {"DFFloat", "SFFloat", "DFFlag", "SFFlag", "DFString", "SFString",
                          "DFInt", "SFInt", "FFlag", "GFFlag", "FFloat", "FString",
                          "DFLog", "SFLog", "FInt", "FLog"}) {
        size_t n = std::string(p).size();
        if (name.size() > n && name.compare(0, n, p) == 0) return name.substr(n);
    }
    return name;
}

bool isAllowedJsonFlag(const std::string& name) {
    for (const char* allowed : kAllowedJsonFlags) if (name == allowed) return true;
    return false;
}

bool validJsonValue(const Flag& f) {
    const std::string v = lower(trim(f.value));
    if (f.name.rfind("DFFlag", 0) == 0 || f.name.rfind("SFFlag", 0) == 0 ||
        f.name.rfind("FFlag", 0) == 0 || f.name.rfind("GFFlag", 0) == 0) {
        return v == "true" || v == "false";
    }
    if (f.name.rfind("DFInt", 0) == 0 || f.name.rfind("SFInt", 0) == 0 ||
        f.name.rfind("FInt", 0) == 0 || f.name.rfind("DFLog", 0) == 0 ||
        f.name.rfind("FLog", 0) == 0) {
        if (v.empty()) return false;
        size_t start = v[0] == '-' ? 1 : 0;
        if (start == v.size()) return false;
        for (size_t i = start; i < v.size(); i++) if (!std::isdigit((unsigned char)v[i])) return false;
        return true;
    }
    return !v.empty();
}

std::string fetchDump(std::string& out, std::string& urlUsed) {
    static const char* urls[] = {
        "https://offsets.imtheo.lol/FFlags.hpp",
        "https://offsets.ntgetwritewatch.workers.dev/FFlags.hpp",
        "https://dev.imtheo.lol/Offsets/FFlags.hpp"
    };
    std::wstring tmp = fs::path(localAppData()).wstring() + L"\\FFlagsLite\\offsets.tmp";
    std::error_code ec;
    fs::create_directories(fs::path(tmp).parent_path(), ec);
    for (const char* url : urls) {
        DeleteFileW(tmp.c_str());
        if (FAILED(URLDownloadToFileW(nullptr, utf8ToWide(url).c_str(), tmp.c_str(), 0, nullptr))) continue;
        std::string body = readTextFile(tmp);
        if (body.find("namespace FFlagOffsets") == std::string::npos || body.find("uintptr_t") == std::string::npos) continue;
        out = std::move(body);
        urlUsed = url;
        DeleteFileW(tmp.c_str());
        return "";
    }
    return "no se pudo descargar el dump de offsets";
}

struct RvaMap { std::unordered_map<std::string, uintptr_t> byClean; size_t count = 0; };

RvaMap parseRvas(const std::string& dump) {
    RvaMap out;
    size_t ns = dump.find("namespace FFlags {");
    if (ns == std::string::npos) return out;
    size_t begin = dump.find('{', ns);
    size_t depth = 0;
    size_t end = dump.size();
    for (size_t i = begin; i < dump.size(); i++) {
        if (dump[i] == '{') depth++;
        else if (dump[i] == '}') { depth--; if (depth == 0) { end = i; break; } }
    }
    size_t pos = begin + 1;
    const std::string needle = "uintptr_t ";
    while (pos < end) {
        pos = dump.find(needle, pos);
        if (pos == std::string::npos || pos >= end) break;
        size_t a = pos + needle.size();
        size_t b = a;
        while (b < end && (std::isalnum((unsigned char)dump[b]) || dump[b] == '_')) b++;
        if (b == a) { pos = a; continue; }
        std::string name = dump.substr(a, b - a);
        size_t eq = dump.find('=', b);
        if (eq == std::string::npos || eq >= end) break;
        size_t h = dump.find("0x", eq);
        if (h == std::string::npos || h >= end || h - eq > 40) { pos = eq + 1; continue; }
        uintptr_t rva = 0;
        for (size_t i = h + 2; i < end; i++) {
            char c = dump[i];
            int v;
            if (c >= '0' && c <= '9') v = c - '0';
            else if (c >= 'a' && c <= 'f') v = c - 'a' + 10;
            else if (c >= 'A' && c <= 'F') v = c - 'A' + 10;
            else break;
            rva = (rva << 4) | (uintptr_t)v;
        }
        out.byClean[stripPrefix(name)] = rva;
        out.count++;
        pos = h;
    }
    return out;
}

std::vector<Flag> validatePreset(const std::vector<Flag>& flags, const RvaMap& map,
                                 std::vector<std::string>& lines) {
    std::vector<Flag> out;
    for (const auto& f : flags) {
        if (!isAllowedJsonFlag(f.name)) {
            lines.push_back("[flag] IGNORADO " + f.name + " (fuera del allowlist)");
            continue;
        }
        if (!map.byClean.count(stripPrefix(f.name))) {
            lines.push_back("[flag] IGNORADO " + f.name + " (no existe en dump)");
            continue;
        }
        if (!validJsonValue(f)) {
            lines.push_back("[flag] IGNORADO " + f.name + " (valor invalido)");
            continue;
        }
        lines.push_back("[flag] VALIDA " + f.name + "=" + f.value);
        out.push_back(f);
    }
    return out;
}

struct ClientInfo {
    DWORD pid = 0;
    uintptr_t base = 0;
    std::wstring exePath;
    std::wstring versionDir;
    std::string version;
};

std::vector<DWORD> robloxPids() {
    std::vector<DWORD> pids;
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return pids;
    PROCESSENTRY32W e{}; e.dwSize = sizeof(e);
    if (Process32FirstW(snap, &e)) {
        do {
            if (_wcsicmp(e.szExeFile, L"robloxplayerbeta.exe") == 0) pids.push_back(e.th32ProcessID);
        } while (Process32NextW(snap, &e));
    }
    CloseHandle(snap);
    return pids;
}

bool moduleForPid(DWORD pid, uintptr_t& base, std::wstring& path) {
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPMODULE | TH32CS_SNAPMODULE32, pid);
    if (snap == INVALID_HANDLE_VALUE) return false;
    MODULEENTRY32W e{}; e.dwSize = sizeof(e);
    bool ok = false;
    if (Module32FirstW(snap, &e)) {
        do {
            if (_wcsicmp(e.szModule, L"robloxplayerbeta.exe") == 0) {
                base = (uintptr_t)e.modBaseAddr;
                path = e.szExePath;
                ok = true;
                break;
            }
        } while (Module32NextW(snap, &e));
    }
    CloseHandle(snap);
    return ok;
}

ClientInfo findClient() {
    ClientInfo info;
    for (DWORD pid : robloxPids()) {
        uintptr_t base = 0; std::wstring path;
        if (!moduleForPid(pid, base, path)) continue;
        fs::path exe(path);
        std::string ver = wideToUtf8(exe.parent_path().filename().wstring());
        if (ver.rfind("version-", 0) != 0) ver.clear();
        return {pid, base, path, exe.parent_path().wstring(), ver};
    }
    return info;
}

std::vector<std::wstring> allVersionDirs() {
    std::wstring local = localAppData();
    std::vector<std::wstring> roots = {
        local + L"\\Roblox\\Versions", local + L"\\Bloxstrap\\Versions",
        local + L"\\Voidstrap\\RblxVersions", local + L"\\Fishstrap\\Versions",
        local + L"\\Froststrap\\Versions", local + L"\\Plexity\\Versions"
    };
    std::vector<std::wstring> dirs;
    for (const auto& root : roots) {
        if (!dirExistsW(root)) continue;
        WIN32_FIND_DATAW fd{};
        HANDLE h = FindFirstFileW((root + L"\\*").c_str(), &fd);
        if (h == INVALID_HANDLE_VALUE) continue;
        do {
            if (!(fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)) continue;
            if (!wcscmp(fd.cFileName, L".") || !wcscmp(fd.cFileName, L"..")) continue;
            std::wstring full = root + L"\\" + fd.cFileName;
            if (fileExistsW(full + L"\\RobloxPlayerBeta.exe") || fileExistsW(full + L"\\RobloxPlayer.exe")) dirs.push_back(full);
        } while (FindNextFileW(h, &fd));
        FindClose(h);
    }
    std::sort(dirs.begin(), dirs.end());
    return dirs;
}

std::wstring chosenVersionDir(const ClientInfo& c) {
    if (!c.versionDir.empty()) return c.versionDir;
    auto dirs = allVersionDirs();
    return dirs.empty() ? L"" : dirs.back();
}

std::wstring writeSettingsAt(const std::wstring& baseDir, const std::vector<Flag>& flags, std::string& err) {
    fs::path dir = fs::path(baseDir) / "ClientSettings";
    std::error_code ec;
    fs::create_directories(dir, ec);
    if (ec) { err = "create ClientSettings: " + ec.message(); return L""; }
    fs::path path = dir / "ClientAppSettings.json";
    std::ostringstream ss;
    ss << "{\n";
    for (size_t i = 0; i < flags.size(); i++) {
        ss << "  \"" << jsonEscape(flags[i].name) << "\": " << robloxValue(flags[i]);
        if (i + 1 < flags.size()) ss << ',';
        ss << '\n';
    }
    ss << "}\n";
    std::ofstream out(path, std::ios::binary | std::ios::trunc);
    if (!out) { err = "write " + wideToUtf8(path.wstring()); return L""; }
    out << ss.str();
    out.close();
    if (!out) { err = "close " + wideToUtf8(path.wstring()); return L""; }
    return path.wstring();
}

bool unlockFramerateCap(std::string& message) {
    fs::path path = fs::path(localAppData()) / "Roblox" / "GlobalBasicSettings_13.xml";
    if (!fileExistsW(path.wstring())) { message = "GlobalBasicSettings_13.xml no existe"; return false; }
    DWORD attr = GetFileAttributesW(path.wstring().c_str());
    if (attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_READONLY)) SetFileAttributesW(path.wstring().c_str(), attr & ~FILE_ATTRIBUTE_READONLY);
    std::string text = readTextFile(path.wstring());
    const std::string open = "<int name=\"FramerateCap\">";
    const std::string close = "</int>";
    size_t a = text.find(open);
    bool changed = false;
    if (a != std::string::npos) {
        size_t b = text.find(close, a + open.size());
        if (b != std::string::npos) {
            text.replace(a + open.size(), b - (a + open.size()), "9999");
            changed = true;
        }
    } else {
        size_t p = text.find("<Properties>");
        if (p != std::string::npos) {
            size_t nl = text.find('\n', p);
            if (nl != std::string::npos) { text.insert(nl + 1, "\t\t\t<int name=\"FramerateCap\">9999</int>\n"); changed = true; }
        }
    }
    if (!changed) { message = "no se encontró FramerateCap ni <Properties>"; SetFileAttributesW(path.wstring().c_str(), attr); return false; }
    std::ofstream out(path, std::ios::binary | std::ios::trunc);
    if (!out) { message = "write GlobalBasicSettings_13.xml"; SetFileAttributesW(path.wstring().c_str(), attr); return false; }
    out << text;
    out.close();
    SetFileAttributesW(path.wstring().c_str(), attr | FILE_ATTRIBUTE_READONLY);
    message = "FramerateCap=9999 (read-only)";
    return true;
}

bool writeRemote(HANDLE proc, uintptr_t address, const void* data, size_t size, std::string& method) {
    using NtWriteFn = LONG (NTAPI*)(HANDLE, PVOID, PVOID, SIZE_T, PSIZE_T);
    FARPROC ntProc = GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "NtWriteVirtualMemory");
    static NtWriteFn ntWrite = ntProc ? reinterpret_cast<NtWriteFn>((void*)ntProc) : nullptr;
    SIZE_T written = 0;
    if (ntWrite && ntWrite(proc, (PVOID)address, (PVOID)data, size, &written) == 0 && written == size) {
        method = "NtWrite";
        return true;
    }
    for (DWORD protect : {DWORD(PAGE_READWRITE), DWORD(PAGE_EXECUTE_READWRITE)}) {
        DWORD old = 0;
        if (!VirtualProtectEx(proc, (LPVOID)address, size, protect, &old)) continue;
        SIZE_T w = 0;
        BOOL ok = WriteProcessMemory(proc, (LPVOID)address, data, size, &w);
        DWORD restore = 0;
        VirtualProtectEx(proc, (LPVOID)address, size, old, &restore);
        if (ok && w == size) { method = protect == PAGE_READWRITE ? "VP+RW" : "VP+ERW"; return true; }
    }
    return false;
}

std::vector<Flag> builtInLiveFlags() {
    std::vector<Flag> out;
    for (const auto& f : kLiveFlags) {
        if (std::string(f.type) == "bool") out.push_back({f.name, f.value ? "True" : "False"});
        else out.push_back({f.name, std::to_string(f.value)});
    }
    return out;
}

std::vector<Flag> loadLivePreset(bool& embedded) {
    std::wstring path = exeDir() + L"\\fflags_live_fuerte.json";
    std::string body = readTextFile(path);
    if (body.find("DFIntTaskSchedulerTargetFps") != std::string::npos) {
        embedded = false;
        return parseFlags(body);
    }
    embedded = true;
    return builtInLiveFlags();
}

bool flagBytes(const Flag& f, std::vector<unsigned char>& bytes) {
    const std::string v = lower(trim(f.value));
    if (f.name.rfind("DFFlag", 0) == 0 || f.name.rfind("SFFlag", 0) == 0 ||
        f.name.rfind("FFlag", 0) == 0 || f.name.rfind("GFFlag", 0) == 0) {
        if (v != "true" && v != "false" && v != "0" && v != "1") return false;
        unsigned char bit = (v == "true" || v == "1") ? 1 : 0;
        bytes.assign(1, bit);
        return true;
    }
    if (f.name.rfind("DFInt", 0) == 0 || f.name.rfind("SFInt", 0) == 0 ||
        f.name.rfind("FInt", 0) == 0 || f.name.rfind("DFLog", 0) == 0 ||
        f.name.rfind("FLog", 0) == 0) {
        char* end = nullptr;
        long value = std::strtol(v.c_str(), &end, 10);
        if (!end || *end != '\0') return false;
        int32_t num = (int32_t)value;
        bytes.assign(sizeof(num), 0);
        std::memcpy(bytes.data(), &num, sizeof(num));
        return true;
    }
    if (f.name.rfind("DFFloat", 0) == 0 || f.name.rfind("SFFloat", 0) == 0 ||
        f.name.rfind("FFloat", 0) == 0) {
        char* end = nullptr;
        float value = std::strtof(v.c_str(), &end);
        if (!end || *end != '\0') return false;
        bytes.assign(sizeof(value), 0);
        std::memcpy(bytes.data(), &value, sizeof(value));
        return true;
    }
    return false;
}

bool writeVerified(HANDLE proc, uintptr_t address, const std::vector<unsigned char>& bytes,
                   std::string& method) {
    std::vector<unsigned char> readback(bytes.size(), 0);
    for (int attempt = 0; attempt < 3; attempt++) {
        if (!writeRemote(proc, address, bytes.data(), bytes.size(), method)) continue;
        SIZE_T got = 0;
        if (ReadProcessMemory(proc, (LPCVOID)address, readback.data(), readback.size(), &got) &&
            got == bytes.size() && std::equal(readback.begin(), readback.end(), bytes.begin())) {
            return true;
        }
    }
    return false;
}

int applyFlagList(const ClientInfo& client, const RvaMap& map, const std::vector<Flag>& flags,
                  std::vector<std::string>& lines) {
    if (!client.pid || !client.base) { lines.push_back("live: Roblox no está corriendo"); return 0; }
    HANDLE proc = OpenProcess(PROCESS_VM_READ | PROCESS_VM_WRITE | PROCESS_VM_OPERATION |
                              PROCESS_QUERY_INFORMATION, FALSE, client.pid);
    if (!proc) { lines.push_back("live: OpenProcess falló " + std::to_string(GetLastError())); return 0; }
    int ok = 0;
    std::unordered_set<std::string> seen;
    for (const auto& f : flags) {
        if (!seen.insert(f.name).second) continue;
        auto it = map.byClean.find(stripPrefix(f.name));
        if (it == map.byClean.end()) {
            lines.push_back(std::string("live SKIP ") + f.name + " (sin RVA)");
            continue;
        }
        std::vector<unsigned char> bytes;
        if (!flagBytes(f, bytes)) {
            lines.push_back(std::string("live SKIP ") + f.name + " (valor no escribible)");
            continue;
        }
        uintptr_t addr = client.base + it->second;
        std::string method;
        bool wrote = writeVerified(proc, addr, bytes, method);
        char line[320];
        std::snprintf(line, sizeof(line), "live %s %s=%s @0x%llx (%s)",
            wrote ? "OK" : "FAIL", f.name.c_str(), f.value.c_str(), (unsigned long long)addr,
            wrote ? method.c_str() : "protected");
        lines.push_back(line);
        if (wrote) ok++;
    }
    CloseHandle(proc);
    return ok;
}

int applyLiveFlags(const ClientInfo& client, const RvaMap& map, const std::vector<Flag>& strongFlags,
                   const std::vector<Flag>& userFlags, std::vector<std::string>& lines) {
    std::vector<Flag> all = strongFlags;
    all.insert(all.end(), userFlags.begin(), userFlags.end());
    return applyFlagList(client, map, all, lines);
}

HWND g_hwnd = nullptr;
HFONT g_uiFont = nullptr;
HFONT g_monoFont = nullptr;
HFONT g_titleFont = nullptr;
HBRUSH g_bgBrush = nullptr;
HBRUSH g_panelBrush = nullptr;
HBRUSH g_accentBrush = nullptr;
HBRUSH g_accent2Brush = nullptr;
HPEN g_linePen = nullptr;
std::atomic<bool> g_busy{false};
std::string g_status = "listo";

void consoleLine(const std::string& line) {
    HANDLE h = GetStdHandle(STD_OUTPUT_HANDLE);
    if (h == INVALID_HANDLE_VALUE) return;
    std::string s = line + "\r\n";
    DWORD written = 0;
    WriteFile(h, s.data(), (DWORD)s.size(), &written, nullptr);
}

void postLog(const std::string& line) {
    consoleLine(line);
    if (!g_hwnd) return;
    auto* text = new std::wstring(utf8ToWide(line));
    PostMessageW(g_hwnd, WM_LOG, 0, (LPARAM)text);
}

void addLog(const std::wstring& line) {
    HWND log = GetDlgItem(g_hwnd, ID_LOG);
    if (!log) return;
    int count = (int)SendMessageW(log, LB_GETCOUNT, 0, 0);
    if (count > 300) SendMessageW(log, LB_DELETESTRING, 0, 0);
    SendMessageW(log, LB_ADDSTRING, 0, (LPARAM)line.c_str());
    SendMessageW(log, LB_SETCURSEL, count, 0);
}

LRESULT CALLBACK buttonProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp, UINT_PTR, DWORD_PTR) {
    if (msg == WM_PAINT) {
        PAINTSTRUCT ps;
        HDC dc = BeginPaint(hwnd, &ps);
        RECT rc; GetClientRect(hwnd, &rc);
        bool disabled = !IsWindowEnabled(hwnd);
        LRESULT st = SendMessageW(hwnd, BM_GETSTATE, 0, 0);
        bool hot = (st & BST_HOT) != 0;
        bool down = (st & BST_PUSHED) != 0;
        HBRUSH br = CreateSolidBrush(cref(disabled ? kLine : down ? kAccent : hot ? kAccent2 : kAccent));
        FillRect(dc, &rc, br);
        DeleteObject(br);
        SetBkMode(dc, TRANSPARENT);
        SetTextColor(dc, RGB(255, 255, 255));
        SelectObject(dc, g_uiFont);
        DrawTextW(dc, L"INYECTAR", -1, &rc, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
        EndPaint(hwnd, &ps);
        return 0;
    }
    if (msg == WM_MOUSEMOVE || msg == WM_MOUSELEAVE || msg == WM_LBUTTONDOWN || msg == WM_LBUTTONUP || msg == WM_ENABLE) InvalidateRect(hwnd, nullptr, FALSE);
    return DefSubclassProc(hwnd, msg, wp, lp);
}

DWORD WINAPI injectThread(LPVOID) {
    bool embedded = false;
    std::vector<Flag> loaded = loadPreset(embedded);
    postLog("[preset] " + std::to_string(loaded.size()) + " flags cargados " + (embedded ? "(interno)" : "(json)"));

    ClientInfo client = findClient();
    if (client.pid) {
        char buf[256];
        std::snprintf(buf, sizeof(buf), "[client] pid=%lu version=%s exe=%s", (unsigned long)client.pid,
            client.version.empty() ? "desconocida" : client.version.c_str(), wideToUtf8(client.exePath).c_str());
        postLog(buf);
    } else postLog("[client] Roblox no corriendo; se escribe la ultima version instalada");

    std::string dump, url;
    std::string err = fetchDump(dump, url);
    if (!err.empty()) {
        postLog("[offsets] error: " + err);
        g_status = "error - revisa el log";
        PostMessageW(g_hwnd, WM_DONE, 0, 0);
        return 0;
    }
    RvaMap map = parseRvas(dump);
    std::string dv = dumpVersion(dump);
    postLog("[offsets] " + url + " build=" + dv + " rvas=" + std::to_string(map.count));

    std::vector<std::string> flagLines;
    std::vector<Flag> flags = validatePreset(loaded, map, flagLines);
    for (const auto& line : flagLines) postLog(line);
    postLog("[flags] " + std::to_string(flags.size()) + "/" + std::to_string(loaded.size()) + " buenas - se escriben esas");
    if (flags.empty()) {
        postLog("[error] no quedaron flags validas");
        g_status = "error - revisa el log";
        PostMessageW(g_hwnd, WM_DONE, 0, 0);
        return 0;
    }

    std::wstring vdir = chosenVersionDir(client);
    if (vdir.empty()) {
        postLog("[error] no hay carpeta version-... instalada");
        g_status = "error - revisa el log";
        PostMessageW(g_hwnd, WM_DONE, 0, 0);
        return 0;
    }
    postLog("[version] " + wideToUtf8(vdir));

    int writes = 0;
    std::wstring p1 = writeSettingsAt(vdir, flags, err);
    if (!p1.empty()) { postLog("[json] " + wideToUtf8(p1)); writes++; } else postLog("[error] " + err);
    std::wstring p2 = writeSettingsAt(fs::path(localAppData()) / "Roblox" / "", flags, err);
    if (!p2.empty()) { postLog("[json] " + wideToUtf8(p2)); writes++; } else postLog("[error] " + err);

    if (!unlockFramerateCap(err)) postLog("[fps] error: " + err);
    else postLog("[fps] " + err);

    bool liveEmbedded = false;
    std::vector<Flag> liveFlags = loadLivePreset(liveEmbedded);
    postLog("[live-preset] " + std::to_string(liveFlags.size()) + " flags potentes " + (liveEmbedded ? "(interno)" : "(json)"));

    int liveApplied = -1;
    std::vector<Flag> liveTargets = liveFlags;
    liveTargets.insert(liveTargets.end(), loaded.begin(), loaded.end());
    if (!client.pid || !client.base) {
        postLog("[live] OMITIDO: Roblox no esta corriendo; abre Roblox y vuelve a INYECTAR");
    } else if (client.version.empty() || dv != client.version) {
        postLog("[live] OMITIDO: dump " + dv + " != cliente " + (client.version.empty() ? "desconocido" : client.version));
    } else {
        std::vector<std::string> lines;
        liveApplied = applyLiveFlags(client, map, liveFlags, loaded, lines);
        for (const auto& line : lines) postLog(line);
        postLog("[live] " + std::to_string(liveApplied) + "/" + std::to_string(liveTargets.size()) + " bypass aplicados y verificados");
    }

    if (writes && liveApplied > 0) g_status = "listo - JSON + live aplicados";
    else if (writes && liveApplied == 0) g_status = "listo - live sin cambios; revisa el log";
    else if (writes) g_status = "listo - abre Roblox y vuelve a INYECTAR";
    else g_status = "error - revisa el log";
    postLog("[done] " + g_status);
    PostMessageW(g_hwnd, WM_DONE, 0, 0);
    return 0;
}

LRESULT CALLBACK wndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_CREATE: {
        g_hwnd = hwnd;
        g_bgBrush = CreateSolidBrush(cref(kBg));
        g_panelBrush = CreateSolidBrush(cref(kPanel));
        g_accentBrush = CreateSolidBrush(cref(kAccent));
        g_accent2Brush = CreateSolidBrush(cref(kAccent2));
        g_linePen = CreatePen(PS_SOLID, 1, cref(kLine));
        g_uiFont = CreateFontW(-19, 0, 0, 0, FW_SEMIBOLD, 0, 0, 0, DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");
        g_monoFont = CreateFontW(-15, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Consolas");
        g_titleFont = CreateFontW(-31, 0, 0, 0, FW_BOLD, 0, 0, 0, DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");
        HWND log = CreateWindowExW(0, L"LISTBOX", nullptr, WS_CHILD | WS_VISIBLE | WS_VSCROLL | LBS_NOINTEGRALHEIGHT,
            28, 150, WIN_W - 56, 330, hwnd, (HMENU)(intptr_t)ID_LOG, nullptr, nullptr);
        SendMessageW(log, WM_SETFONT, (WPARAM)g_monoFont, TRUE);
        HWND btn = CreateWindowExW(0, L"BUTTON", nullptr, WS_CHILD | WS_VISIBLE | BS_OWNERDRAW,
            28, WIN_H - 78, WIN_W - 56, 50, hwnd, (HMENU)(intptr_t)ID_INJECT, nullptr, nullptr);
        SetWindowSubclass(btn, buttonProc, 0, 0);
        SetTimer(hwnd, ID_TIMER, 100, nullptr);
        return 0;
    }
    case WM_TIMER:
        EnableWindow(GetDlgItem(hwnd, ID_INJECT), g_busy.load() ? FALSE : TRUE);
        return 0;
    case WM_COMMAND:
        if (LOWORD(wp) == ID_INJECT && !g_busy.load()) {
            g_busy.store(true);
            g_status = "inyectando...";
            InvalidateRect(hwnd, nullptr, TRUE);
            addLog(L"");
            addLog(L">> INYECTAR");
            CreateThread(nullptr, 0, injectThread, nullptr, 0, nullptr);
        }
        return 0;
    case WM_LOG: {
        auto* text = (std::wstring*)lp;
        if (text) { addLog(*text); delete text; }
        return 0;
    }
    case WM_DONE:
        g_busy.store(false);
        InvalidateRect(hwnd, nullptr, TRUE);
        return 0;
    case WM_CTLCOLORLISTBOX:
        SetBkColor((HDC)wp, cref(kPanel));
        SetTextColor((HDC)wp, cref(kText));
        return (LRESULT)g_panelBrush;
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps; HDC dc = BeginPaint(hwnd, &ps);
        RECT rc; GetClientRect(hwnd, &rc);
        FillRect(dc, &rc, g_bgBrush);
        RECT top{0, 0, rc.right, 128}; FillRect(dc, &top, g_panelBrush);
        RECT stripe{0, 126, rc.right, 128}; FillRect(dc, &stripe, g_accentBrush);
        SetBkMode(dc, TRANSPARENT);
        SelectObject(dc, g_titleFont); SetTextColor(dc, cref(kText));
        RECT title{28, 26, 500, 76}; DrawTextW(dc, L"FFLAGS INJECTOR", -1, &title, DT_LEFT | DT_VCENTER | DT_SINGLELINE);
        SelectObject(dc, g_uiFont); SetTextColor(dc, cref(kAccent));
        RECT sub{30, 82, 300, 112}; DrawTextW(dc, L"NADA MAS", -1, &sub, DT_LEFT | DT_VCENTER | DT_SINGLELINE);
        SelectObject(dc, g_monoFont); SetTextColor(dc, cref(kMuted));
        RECT status{28, 132, rc.right - 28, 150}; DrawTextW(dc, utf8ToWide(g_status).c_str(), -1, &status, DT_LEFT | DT_VCENTER | DT_SINGLELINE);
        RECT panel{28, 150, rc.right - 28, 480};
        SelectObject(dc, g_linePen);
        MoveToEx(dc, panel.left, panel.top, nullptr); LineTo(dc, panel.right, panel.top);
        LineTo(dc, panel.right, panel.bottom); LineTo(dc, panel.left, panel.bottom); LineTo(dc, panel.left, panel.top);
        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_LBUTTONDOWN: {
        POINT p{LOWORD(lp), HIWORD(lp)};
        RECT close{WIN_W - 44, 18, WIN_W - 12, 50};
        if (PtInRect(&close, p)) PostMessageW(hwnd, WM_CLOSE, 0, 0);
        return 0;
    }
    case WM_NCHITTEST: {
        LRESULT hit = DefWindowProcW(hwnd, msg, wp, lp);
        return hit == HTCLIENT ? HTCAPTION : hit;
    }
    case WM_DESTROY:
        KillTimer(hwnd, ID_TIMER);
        if (g_uiFont) DeleteObject(g_uiFont);
        if (g_monoFont) DeleteObject(g_monoFont);
        if (g_titleFont) DeleteObject(g_titleFont);
        if (g_bgBrush) DeleteObject(g_bgBrush);
        if (g_panelBrush) DeleteObject(g_panelBrush);
        if (g_accentBrush) DeleteObject(g_accentBrush);
        if (g_accent2Brush) DeleteObject(g_accent2Brush);
        if (g_linePen) DeleteObject(g_linePen);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

int selftest() {
    bool embedded = false;
    auto flags = loadPreset(embedded);
    std::string dump, url;
    std::string err = fetchDump(dump, url);
    if (!err.empty()) { std::printf("SELFTEST_FAIL %s\n", err.c_str()); return 2; }
    RvaMap map = parseRvas(dump);
    std::vector<std::string> ignored;
    size_t allowlisted = 0;
    for (const auto& f : flags) if (isAllowedJsonFlag(f.name)) allowlisted++;
    size_t valid = validatePreset(flags, map, ignored).size();
    bool liveEmbedded = false;
    auto liveFlags = loadLivePreset(liveEmbedded);
    size_t liveInDump = 0;
    for (const auto& f : liveFlags) if (map.byClean.count(stripPrefix(f.name))) liveInDump++;
    ClientInfo c = findClient();
    std::printf("SELFTEST_OK build=%s url=%s rvas=%zu allowlist=%zu/%zu validas=%zu/%zu live=%zu/%zu client_pid=%lu\n",
        dumpVersion(dump).c_str(), url.c_str(), map.count, allowlisted, flags.size(), valid, flags.size(),
        liveInDump, liveFlags.size(), (unsigned long)c.pid);
    for (const auto& line : ignored) std::printf("%s\n", line.c_str());
    return 0;
}

} // namespace

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, PWSTR, int) {
    int argc = 0;
    LPWSTR* argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (argc > 1 && wcscmp(argv[1], L"--selftest") == 0) return selftest();

    if (!GetConsoleWindow()) {
        AllocConsole();
        SetConsoleOutputCP(CP_UTF8);
        SetConsoleTitleW(L"FFLAGS INJECTOR console");
    }

    INITCOMMONCONTROLSEX icc{}; icc.dwSize = sizeof(icc); icc.dwICC = ICC_STANDARD_CLASSES;
    InitCommonControlsEx(&icc);

    const wchar_t* cls = L"FFlagsLiteDarkConsole";
    WNDCLASSEXW wc{}; wc.cbSize = sizeof(wc); wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = wndProc; wc.hInstance = instance; wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.hbrBackground = g_bgBrush; wc.lpszClassName = cls;
    RegisterClassExW(&wc);

    int x = (GetSystemMetrics(SM_CXSCREEN) - WIN_W) / 2;
    int y = (GetSystemMetrics(SM_CYSCREEN) - WIN_H) / 2;
    HWND hwnd = CreateWindowExW(WS_EX_LAYERED, cls, L"FFLAGS INJECTOR", WS_POPUP | WS_VISIBLE | WS_CLIPCHILDREN,
        x < 0 ? 0 : x, y < 0 ? 0 : y, WIN_W, WIN_H, nullptr, nullptr, instance, nullptr);
    if (!hwnd) return 1;
    SetLayeredWindowAttributes(hwnd, 0, 248, LWA_ALPHA);
    ShowWindow(hwnd, SW_SHOW); UpdateWindow(hwnd);
    consoleLine("FFLAGS INJECTOR ready. presiona INYECTAR.");

    MSG msg{};
    while (GetMessageW(&msg, nullptr, 0, 0)) { TranslateMessage(&msg); DispatchMessageW(&msg); }
    return 0;
}
