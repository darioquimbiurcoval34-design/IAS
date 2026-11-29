// C++17 / Win32 x64 / native GUI / no WebView2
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
#include <filesystem>
#include <fstream>
#include <iterator>
#include <map>
#include <memory>
#include <optional>
#include <sstream>
#include <string>
#include <thread>
#include <unordered_map>
#include <utility>
#include <vector>

namespace fs = std::filesystem;
namespace {

#ifndef LB_SETFONT
#define LB_SETFONT (LB_INITSTORAGE + 4)
#endif

constexpr int ID_EXIT = 1001;
constexpr int ID_INJECT = 1002;
constexpr int ID_PICK = 1003;
constexpr int ID_STATUS = 1004;
constexpr int ID_LOG = 1005;
constexpr int ID_TIMER = 1006;
constexpr UINT WM_LOG = WM_APP + 1;
constexpr UINT WM_DONE = WM_APP + 2;

struct Rgb { unsigned char r, g, b; };
constexpr Rgb kBg{11, 13, 18};
constexpr Rgb kPanel{18, 21, 29};
constexpr Rgb kPanel2{24, 28, 38};
constexpr Rgb kLine{39, 45, 60};
constexpr Rgb kText{236, 239, 246};
constexpr Rgb kMuted{142, 151, 171};
constexpr Rgb kAccent{255, 82, 143};
constexpr Rgb kAccent2{120, 84, 255};
COLORREF cref(Rgb c) { return RGB(c.r, c.g, c.b); }

std::string lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) {
        return static_cast<char>(std::tolower(c));
    });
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
    DWORD attr = GetFileAttributesW(p.c_str());
    return attr != INVALID_FILE_ATTRIBUTES && !(attr & FILE_ATTRIBUTE_DIRECTORY);
}

bool dirExistsW(const std::wstring& p) {
    DWORD attr = GetFileAttributesW(p.c_str());
    return attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY);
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

std::wstring defaultPresetPath() { return exeDir() + L"\\fflags_bloxfruits_fps.json"; }

std::string jsonEscape(const std::string& s) {
    std::string out;
    out.reserve(s.size() + 8);
    for (unsigned char c : s) {
        switch (c) {
        case '\\': out += "\\\\"; break;
        case '"': out += "\\\""; break;
        case '\n': out += "\\n"; break;
        case '\r': out += "\\r"; break;
        case '\t': out += "\\t"; break;
        default:
            if (c < 0x20) {
                char tmp[8];
                std::snprintf(tmp, sizeof(tmp), "\\u%04x", c);
                out += tmp;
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
        case 'u': {
            if (i + 4 > s.size()) return false;
            unsigned cp = 0;
            for (int k = 0; k < 4; k++) {
                char h = s[i++];
                cp <<= 4;
                if (h >= '0' && h <= '9') cp |= (unsigned)(h - '0');
                else if (h >= 'a' && h <= 'f') cp |= (unsigned)(h - 'a' + 10);
                else if (h >= 'A' && h <= 'F') cp |= (unsigned)(h - 'A' + 10);
                else return false;
            }
            if (cp < 0x80) out += (char)cp;
            else if (cp < 0x800) {
                out += (char)(0xC0 | (cp >> 6));
                out += (char)(0x80 | (cp & 0x3F));
            } else {
                out += (char)(0xE0 | (cp >> 12));
                out += (char)(0x80 | ((cp >> 6) & 0x3F));
                out += (char)(0x80 | (cp & 0x3F));
            }
            break;
        }
        default: return false;
        }
    }
    return false;
}

struct Flag {
    std::string name;
    std::string value;
    std::string type;
};

std::string inferType(const std::string& value) {
    std::string v = lower(trim(value));
    if (v == "true" || v == "false" || v == "yes" || v == "no") return "bool";
    if (v.find('.') != std::string::npos) {
        try { std::stod(v); return "float"; } catch (...) {}
    }
    try { std::stoll(v); return "int"; } catch (...) {}
    return "string";
}

std::string valueForJson(const Flag& f) {
    std::string t = lower(f.type.empty() ? inferType(f.value) : f.type);
    if (t == "bool") return (lower(f.value) == "true" || lower(f.value) == "yes" || f.value == "1") ? "true" : "false";
    if (t == "int" || t == "float") return trim(f.value);
    return "\"" + jsonEscape(f.value) + "\"";
}

std::vector<Flag> parseFlags(const std::string& text) {
    std::vector<Flag> flags;
    size_t pos = 0;
    while (pos < text.size()) {
        size_t q1 = text.find('"', pos);
        if (q1 == std::string::npos) break;
        size_t q2 = q1 + 1;
        bool escaped = false;
        while (q2 < text.size()) {
            char c = text[q2++];
            if (escaped) { escaped = false; continue; }
            if (c == '\\') { escaped = true; continue; }
            if (c == '"') break;
        }
        if (q2 > text.size()) break;
        std::string rawName = text.substr(q1, q2 - q1);
        std::string name;
        if (!jsonDecodeString(rawName, name)) { pos = q2; continue; }

        size_t colon = text.find(':', q2);
        if (colon == std::string::npos) break;
        size_t vstart = colon + 1;
        while (vstart < text.size() && std::isspace((unsigned char)text[vstart])) vstart++;
        if (vstart >= text.size()) break;

        std::string rawValue;
        if (text[vstart] == '"') {
            bool esc = false;
            size_t i = vstart + 1;
            for (; i < text.size(); i++) {
                char c = text[i];
                if (esc) { esc = false; continue; }
                if (c == '\\') { esc = true; continue; }
                if (c == '"') { i++; break; }
            }
            rawValue = text.substr(vstart, i - vstart);
        } else {
            size_t i = vstart;
            while (i < text.size() && text[i] != ',' && text[i] != '}' && text[i] != '\n' && text[i] != '\r') i++;
            rawValue = trim(text.substr(vstart, i - vstart));
        }

        std::string value;
        if (!rawValue.empty() && rawValue[0] == '"') jsonDecodeString(rawValue, value);
        else value = trim(rawValue);

        auto objEnd = text.find('}', vstart);
        std::string type;
        if (objEnd != std::string::npos) {
            size_t ts = text.find("\"type\"", vstart);
            if (ts != std::string::npos && ts < objEnd) {
                size_t tc = text.find(':', ts + 6);
                if (tc != std::string::npos && tc < objEnd) {
                    size_t t1 = text.find('"', tc);
                    size_t t2 = t1 == std::string::npos ? std::string::npos : text.find('"', t1 + 1);
                    if (t1 != std::string::npos && t2 != std::string::npos && t2 < objEnd) type = text.substr(t1 + 1, t2 - t1 - 1);
                }
            }
        }

        if (!name.empty() && !value.empty()) flags.push_back({name, value, type});
        pos = vstart + rawValue.size();
    }
    return flags;
}

std::vector<Flag> loadPreset(const std::wstring& path) {
    std::ifstream in(fs::path(path), std::ios::binary);
    if (!in) return {};
    std::string text((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    return parseFlags(text);
}

std::string readTextFile(const std::wstring& path) {
    std::ifstream in(fs::path(path), std::ios::binary);
    if (!in) return "";
    return std::string((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
}

std::vector<std::string> dumpFlagNames(const std::string& text) {
    std::vector<std::string> out;
    size_t pos = 0;
    const std::string needle = "uintptr_t ";
    while ((pos = text.find(needle, pos)) != std::string::npos) {
        size_t a = pos + needle.size();
        size_t b = a;
        while (b < text.size() && (std::isalnum((unsigned char)text[b]) || text[b] == '_')) b++;
        if (b > a) out.push_back(text.substr(a, b - a));
        pos = b > a ? b : a;
    }
    return out;
}

std::string stripFlagPrefix(const std::string& name) {
    static const std::vector<std::string> prefixes = {
        "DFFloat", "SFFloat", "DFFlag", "SFFlag", "DFString", "SFString",
        "DFInt", "SFInt", "FFlag", "GFFlag", "FFloat", "FString",
        "DFLog", "SFLog", "FInt", "FLog"
    };
    for (const auto& p : prefixes) {
        if (name.rfind(p, 0) == 0 && name.size() > p.size()) return name.substr(p.size());
    }
    return name;
}

bool dumpHasFlag(const std::vector<std::string>& names, const std::string& fullName) {
    std::string clean = stripFlagPrefix(fullName);
    for (const auto& n : names) if (n == fullName || n == clean) return true;
    return false;
}

std::string dumpVersion(const std::string& text) {
    const std::string needle = "ClientVersion = \"";
    size_t p = text.find(needle);
    if (p == std::string::npos) return "";
    p += needle.size();
    size_t e = text.find('"', p);
    if (e == std::string::npos) return "";
    return text.substr(p, e - p);
}

std::string fetchDump(std::string& out, std::string& usedUrl) {
    static const char* urls[] = {
        "https://offsets.imtheo.lol/FFlags.hpp",
        "https://offsets.ntgetwritewatch.workers.dev/FFlags.hpp",
        "https://dev.imtheo.lol/Offsets/FFlags.hpp"
    };
    std::wstring tmp = fs::path(localAppData()).wstring() + L"\\FFlagsLite\\FFlags.hpp.tmp";
    std::error_code ec;
    fs::create_directories(fs::path(tmp).parent_path(), ec);
    for (const char* url : urls) {
        DeleteFileW(tmp.c_str());
        HRESULT hr = URLDownloadToFileW(nullptr, utf8ToWide(url).c_str(), tmp.c_str(), 0, nullptr);
        if (FAILED(hr)) continue;
        std::string body = readTextFile(tmp);
        if (body.find("namespace FFlagOffsets") == std::string::npos || body.find("uintptr_t") == std::string::npos) continue;
        out = std::move(body);
        usedUrl = url;
        DeleteFileW(tmp.c_str());
        return "";
    }
    return "No se pudo descargar el dump de offsets.";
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
    PROCESSENTRY32W e{};
    e.dwSize = sizeof(e);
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
    MODULEENTRY32W e{};
    e.dwSize = sizeof(e);
    bool found = false;
    if (Module32FirstW(snap, &e)) {
        do {
            if (_wcsicmp(e.szModule, L"robloxplayerbeta.exe") == 0) {
                base = reinterpret_cast<uintptr_t>(e.modBaseAddr);
                path = e.szExePath;
                found = true;
                break;
            }
        } while (Module32NextW(snap, &e));
    }
    CloseHandle(snap);
    return found;
}

ClientInfo findRunningClient() {
    ClientInfo info;
    for (DWORD pid : robloxPids()) {
        uintptr_t base = 0;
        std::wstring path;
        if (!moduleForPid(pid, base, path)) continue;
        fs::path exe(path);
        std::wstring dir = exe.parent_path().wstring();
        std::string ver = wideToUtf8(exe.parent_path().filename().wstring());
        if (ver.rfind("version-", 0) != 0) ver.clear();
        info = {pid, base, path, dir, ver};
        return info;
    }
    return info;
}

std::vector<std::wstring> versionRoots() {
    std::wstring local = localAppData();
    return {
        local + L"\\Roblox\\Versions",
        local + L"\\Bloxstrap\\Versions",
        local + L"\\Voidstrap\\RblxVersions",
        local + L"\\Fishstrap\\Versions",
        local + L"\\Froststrap\\Versions",
        local + L"\\Plexity\\Versions"
    };
}

std::vector<std::wstring> allVersionDirs() {
    std::vector<std::wstring> dirs;
    for (const auto& root : versionRoots()) {
        if (!dirExistsW(root)) continue;
        WIN32_FIND_DATAW fd{};
        std::wstring pattern = root + L"\\*";
        HANDLE h = FindFirstFileW(pattern.c_str(), &fd);
        if (h == INVALID_HANDLE_VALUE) continue;
        do {
            if (!(fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)) continue;
            if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0) continue;
            std::wstring full = root + L"\\" + fd.cFileName;
            if (fileExistsW(full + L"\\RobloxPlayerBeta.exe") || fileExistsW(full + L"\\RobloxPlayer.exe")) dirs.push_back(full);
        } while (FindNextFileW(h, &fd));
        FindClose(h);
    }
    return dirs;
}

std::wstring chooseVersionDir(const ClientInfo& client) {
    if (!client.versionDir.empty()) return client.versionDir;
    auto dirs = allVersionDirs();
    if (dirs.empty()) return L"";
    std::sort(dirs.begin(), dirs.end());
    return dirs.back();
}

bool writeClientSettings(const std::wstring& versionDir, const std::vector<Flag>& flags, std::string& err, std::wstring& outPath) {
    if (versionDir.empty()) { err = "No hay carpeta de version de Roblox."; return false; }
    fs::path settingsDir = fs::path(versionDir) / "ClientSettings";
    std::error_code ec;
    fs::create_directories(settingsDir, ec);
    if (ec) { err = "No se pudo crear ClientSettings: " + ec.message(); return false; }
    fs::path jsonPath = settingsDir / "ClientAppSettings.json";
    outPath = jsonPath.wstring();
    std::string current = readTextFile(outPath);
    std::vector<Flag> merged = parseFlags(current);
    for (const auto& f : flags) {
        auto it = std::find_if(merged.begin(), merged.end(), [&](const Flag& e) { return e.name == f.name; });
        if (it == merged.end()) merged.push_back(f);
        else *it = f;
    }
    std::ostringstream ss;
    ss << "{\n";
    for (size_t i = 0; i < merged.size(); i++) {
        ss << "  \"" << jsonEscape(merged[i].name) << "\": " << valueForJson(merged[i]);
        if (i + 1 < merged.size()) ss << ',';
        ss << '\n';
    }
    ss << "}\n";
    std::ofstream out(jsonPath, std::ios::binary | std::ios::trunc);
    if (!out) { err = "No se pudo escribir " + wideToUtf8(outPath); return false; }
    out << ss.str();
    out.close();
    if (!out) { err = "Error cerrando " + wideToUtf8(outPath); return false; }
    return true;
}

struct RvaEntry { std::string name; uintptr_t rva; };

std::vector<RvaEntry> parseRvas(const std::string& dump) {
    std::vector<RvaEntry> out;
    size_t pos = 0;
    const std::string needle = "uintptr_t ";
    while ((pos = dump.find(needle, pos)) != std::string::npos) {
        size_t a = pos + needle.size();
        size_t b = a;
        while (b < dump.size() && (std::isalnum((unsigned char)dump[b]) || dump[b] == '_')) b++;
        if (b == a) { pos = a; continue; }
        std::string name = dump.substr(a, b - a);
        size_t eq = dump.find('=', b);
        if (eq == std::string::npos) break;
        size_t hpos = dump.find("0x", eq);
        if (hpos == std::string::npos || hpos - eq > 40) { pos = eq + 1; continue; }
        uintptr_t rva = 0;
        for (size_t i = hpos + 2; i < dump.size(); i++) {
            char c = dump[i];
            int v;
            if (c >= '0' && c <= '9') v = c - '0';
            else if (c >= 'a' && c <= 'f') v = c - 'a' + 10;
            else if (c >= 'A' && c <= 'F') v = c - 'A' + 10;
            else break;
            rva = (rva << 4) | (uintptr_t)v;
        }
        out.push_back({name, rva});
        pos = hpos;
    }
    return out;
}

bool writeBoolRemote(HANDLE proc, uintptr_t address, bool value) {
    unsigned char v = value ? 1 : 0;
    return WriteProcessMemory(proc, reinterpret_cast<LPVOID>(address), &v, 1, nullptr) != FALSE;
}

bool writeIntRemote(HANDLE proc, uintptr_t address, int64_t value) {
    return WriteProcessMemory(proc, reinterpret_cast<LPVOID>(address), &value, sizeof(value), nullptr) != FALSE;
}

bool writeFloatRemote(HANDLE proc, uintptr_t address, float value) {
    return WriteProcessMemory(proc, reinterpret_cast<LPVOID>(address), &value, sizeof(value), nullptr) != FALSE;
}

int applyLive(const ClientInfo& client, const std::vector<Flag>& flags, const std::string& dump, std::string& err) {
    if (!client.pid || !client.base) { err = "Roblox corriendo no detectado."; return 0; }
    std::string dumpVer = dumpVersion(dump);
    if (dumpVer.empty() || (!client.version.empty() && dumpVer != client.version)) {
        err = "Dump " + (dumpVer.empty() ? "sin version" : dumpVer) + " no coincide con " + (client.version.empty() ? "version desconocida" : client.version);
        return 0;
    }
    auto rvas = parseRvas(dump);
    HANDLE proc = OpenProcess(PROCESS_VM_WRITE | PROCESS_VM_OPERATION | PROCESS_QUERY_INFORMATION, FALSE, client.pid);
    if (!proc) { err = "OpenProcess fallo: " + std::to_string(GetLastError()); return 0; }

    std::unordered_map<std::string, uintptr_t> map;
    map.reserve(rvas.size() * 2);
    for (const auto& e : rvas) {
        map[e.name] = e.rva;
        std::string clean = stripFlagPrefix(e.name);
        if (!clean.empty() && clean != e.name) map[clean] = e.rva;
    }

    int applied = 0;
    std::vector<std::string> misses;
    for (const auto& f : flags) {
        std::string clean = stripFlagPrefix(f.name);
        auto it = map.find(f.name);
        if (it == map.end()) it = map.find(clean);
        if (it == map.end()) { misses.push_back(f.name); continue; }
        uintptr_t address = client.base + it->second;
        std::string type = lower(f.type.empty() ? inferType(f.value) : f.type);
        bool ok = false;
        if (type == "bool") ok = writeBoolRemote(proc, address, lower(f.value) == "true" || lower(f.value) == "yes" || f.value == "1");
        else if (type == "int") { try { ok = writeIntRemote(proc, address, std::stoll(trim(f.value))); } catch (...) {} }
        else if (type == "float") { try { ok = writeFloatRemote(proc, address, (float)std::stod(trim(f.value))); } catch (...) {} }
        if (ok) applied++;
    }
    CloseHandle(proc);
    if (applied == 0 && !misses.empty()) err = "Ningun flag en el dump. Ejemplo: " + misses.front();
    return applied;
}

HWND g_hwnd = nullptr;
HFONT g_font = nullptr;
HFONT g_fontBig = nullptr;
HFONT g_fontMono = nullptr;
HBRUSH g_bgBrush = nullptr;
HBRUSH g_panelBrush = nullptr;
HBRUSH g_panel2Brush = nullptr;
HBRUSH g_accentBrush = nullptr;
HBRUSH g_accent2Brush = nullptr;
HPEN g_linePen = nullptr;
std::wstring g_presetPath;
std::atomic<bool> g_busy{false};

void postLog(const std::string& line) {
    if (!g_hwnd) return;
    auto* text = new std::wstring(utf8ToWide(line));
    PostMessageW(g_hwnd, WM_LOG, 0, reinterpret_cast<LPARAM>(text));
}

void setStatus(const std::wstring& text) {
    if (g_hwnd) SetDlgItemTextW(g_hwnd, ID_STATUS, text.c_str());
}

void paintButton(HWND hwnd, HDC dc, RECT rc, UINT state) {
    bool hover = (state & CDIS_HOT) != 0;
    bool down = (state & CDIS_SELECTED) != 0;
    bool disabled = (state & CDIS_DISABLED) != 0;
    Rgb a = hover ? kAccent2 : kAccent;
    if (down) a = kAccent;
    if (disabled) a = kLine;
    HBRUSH br = CreateSolidBrush(cref(a));
    FillRect(dc, &rc, br);
    DeleteObject(br);
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, disabled ? cref(kLine) : RGB(255, 255, 255));
    SelectObject(dc, g_font);
    std::wstring label(128, L'\0');
    int n = GetWindowTextW(hwnd, label.data(), (int)label.size());
    label.resize(n > 0 ? (size_t)n : 0);
    DrawTextW(dc, label.c_str(), (int)label.size(), &rc, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
}

void paintExit(HWND, HDC dc, RECT rc, UINT state) {
    bool hover = (state & CDIS_HOT) != 0;
    HBRUSH br = CreateSolidBrush(cref(hover ? kPanel2 : kPanel));
    FillRect(dc, &rc, br);
    DeleteObject(br);
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, cref(hover ? kAccent : kMuted));
    SelectObject(dc, g_font);
    DrawTextW(dc, L"x", 1, &rc, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
}

LRESULT CALLBACK btnProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp, UINT_PTR, DWORD_PTR) {
    if (msg == WM_PAINT) {
        HDC dc = BeginPaint(hwnd, nullptr);
        RECT rc; GetClientRect(hwnd, &rc);
        UINT state = 0;
        LRESULT bs = SendMessageW(hwnd, BM_GETSTATE, 0, 0);
        if (bs & BST_HOT) state |= CDIS_HOT;
        if (bs & BST_PUSHED) state |= CDIS_SELECTED;
        if (!IsWindowEnabled(hwnd)) state |= CDIS_DISABLED;
        if (GetDlgCtrlID(hwnd) == ID_EXIT) paintExit(hwnd, dc, rc, state);
        else paintButton(hwnd, dc, rc, state);
        EndPaint(hwnd, nullptr);
        return 0;
    }
    if (msg == WM_MOUSEMOVE || msg == WM_MOUSELEAVE || msg == WM_LBUTTONDOWN || msg == WM_LBUTTONUP || msg == WM_ENABLE) {
        InvalidateRect(hwnd, nullptr, FALSE);
    }
    return DefSubclassProc(hwnd, msg, wp, lp);
}

HWND makeButton(HWND parent, int id, const wchar_t* text, int x, int y, int w, int h) {
    HWND b = CreateWindowExW(0, L"BUTTON", text,
        WS_CHILD | WS_VISIBLE | BS_OWNERDRAW,
        x, y, w, h, parent, reinterpret_cast<HMENU>((intptr_t)id), nullptr, nullptr);
    SetWindowSubclass(b, btnProc, 0, 0);
    return b;
}

void addLog(const std::wstring& text) {
    HWND log = GetDlgItem(g_hwnd, ID_LOG);
    if (!log) return;
    int count = (int)SendMessageW(log, LB_GETCOUNT, 0, 0);
    if (count > 240) SendMessageW(log, LB_DELETESTRING, 0, 0);
    SendMessageW(log, LB_ADDSTRING, 0, (LPARAM)text.c_str());
    SendMessageW(log, LB_SETCURSEL, count, 0);
}

void pickPreset() {
    wchar_t file[MAX_PATH]{};
    OPENFILENAMEW ofn{};
    ofn.lStructSize = sizeof(ofn);
    ofn.hwndOwner = g_hwnd;
    ofn.lpstrFilter = L"JSON\0*.json\0Todos\0*.*\0";
    ofn.lpstrFile = file;
    ofn.nMaxFile = MAX_PATH;
    ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST;
    std::wstring initial = g_presetPath;
    ofn.lpstrInitialDir = initial.c_str();
    if (GetOpenFileNameW(&ofn)) {
        g_presetPath = file;
        setStatus(L"Preset: " + g_presetPath);
        addLog(L"Preset cargado: " + g_presetPath);
    }
}

DWORD WINAPI injectThread(LPVOID) {
    std::vector<Flag> flags = loadPreset(g_presetPath);
    if (flags.empty()) {
        postLog("[error] preset vacio o invalido: " + wideToUtf8(g_presetPath));
        PostMessageW(g_hwnd, WM_DONE, 0, 0);
        return 0;
    }
    postLog("[flags] " + std::to_string(flags.size()) + " flags cargados");

    ClientInfo client = findRunningClient();
    if (client.pid) {
        postLog("[client] pid " + std::to_string(client.pid) + " version " + (client.version.empty() ? "desconocida" : client.version));
        postLog("[client] exe " + wideToUtf8(client.exePath));
    } else {
        postLog("[client] Roblox no esta corriendo; se escribira la version instalada");
    }

    std::wstring vdir = chooseVersionDir(client);
    if (vdir.empty()) {
        postLog("[error] no se encontro carpeta de version de Roblox");
        PostMessageW(g_hwnd, WM_DONE, 0, 0);
        return 0;
    }
    postLog("[version] " + wideToUtf8(vdir));

    std::string err;
    std::wstring jsonPath;
    if (!writeClientSettings(vdir, flags, err, jsonPath)) {
        postLog("[error] " + err);
        PostMessageW(g_hwnd, WM_DONE, 0, 0);
        return 0;
    }
    postLog("[json] " + wideToUtf8(jsonPath));

    std::string dump, usedUrl;
    std::string dumpErr = fetchDump(dump, usedUrl);
    if (!dumpErr.empty()) {
        postLog("[offsets] " + dumpErr);
        PostMessageW(g_hwnd, WM_DONE, 0, 0);
        return 0;
    }
    std::string dumpVer = dumpVersion(dump);
    auto names = dumpFlagNames(dump);
    size_t resolved = 0;
    for (const auto& f : flags) if (dumpHasFlag(names, f.name)) resolved++;
    postLog("[offsets] " + usedUrl);
    postLog("[offsets] dump " + dumpVer + " flags resueltos " + std::to_string(resolved) + "/" + std::to_string(flags.size()));

    int applied = applyLive(client, flags, dump, err);
    if (applied > 0) postLog("[live] " + std::to_string(applied) + " flags aplicados en memoria");
    else postLog("[live] omitido: " + err);

    postLog(resolved == flags.size() ? "[done] listo" : "[done] JSON listo; revisa flags no resueltos");
    PostMessageW(g_hwnd, WM_DONE, 0, 0);
    return 0;
}

LRESULT CALLBACK wndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_CREATE: {
        g_hwnd = hwnd;
        g_bgBrush = CreateSolidBrush(cref(kBg));
        g_panelBrush = CreateSolidBrush(cref(kPanel));
        g_panel2Brush = CreateSolidBrush(cref(kPanel2));
        g_accentBrush = CreateSolidBrush(cref(kAccent));
        g_accent2Brush = CreateSolidBrush(cref(kAccent2));
        g_linePen = CreatePen(PS_SOLID, 1, cref(kLine));
        g_font = CreateFontW(-18, 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
            OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");
        g_fontBig = CreateFontW(-30, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
            OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");
        g_fontMono = CreateFontW(-15, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
            OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Consolas");

        g_presetPath = defaultPresetPath();
        if (!fileExistsW(g_presetPath)) g_presetPath.clear();

        makeButton(hwnd, ID_EXIT, L"x", 870, 16, 34, 30);
        CreateWindowExW(0, L"STATIC", L"FFLAGS INJECTOR", WS_CHILD | WS_VISIBLE | SS_LEFT,
            32, 44, 560, 48, hwnd, nullptr, nullptr, nullptr);
        CreateWindowExW(0, L"STATIC", L"nada mas.", WS_CHILD | WS_VISIBLE | SS_LEFT,
            34, 96, 260, 24, hwnd, nullptr, nullptr, nullptr);

        CreateWindowExW(0, L"STATIC", g_presetPath.empty() ? L"Preset: no encontrado" : (L"Preset: " + g_presetPath).c_str(),
            WS_CHILD | WS_VISIBLE | SS_LEFT | SS_NOTIFY, 32, 142, 830, 24, hwnd, reinterpret_cast<HMENU>((intptr_t)ID_STATUS), nullptr, nullptr);

        HWND log = CreateWindowExW(0, L"LISTBOX", nullptr,
            WS_CHILD | WS_VISIBLE | WS_BORDER | WS_VSCROLL | LBS_NOINTEGRALHEIGHT | LBS_NOTIFY,
            32, 184, 872, 296, hwnd, reinterpret_cast<HMENU>((intptr_t)ID_LOG), nullptr, nullptr);
        SendMessageW(log, LB_SETFONT, (WPARAM)g_fontMono, TRUE);

        makeButton(hwnd, ID_PICK, L"ELEGIR JSON", 32, 502, 170, 46);
        makeButton(hwnd, ID_INJECT, L"INYECTAR", 214, 502, 690, 46);
        SetTimer(hwnd, ID_TIMER, 80, nullptr);
        return 0;
    }
    case WM_TIMER: {
        if (wp == ID_TIMER) {
            HWND inj = GetDlgItem(hwnd, ID_INJECT);
            HWND pick = GetDlgItem(hwnd, ID_PICK);
            bool busy = g_busy.load();
            bool ready = !g_presetPath.empty() && fileExistsW(g_presetPath);
            EnableWindow(inj, !busy && ready ? TRUE : FALSE);
            EnableWindow(pick, busy ? FALSE : TRUE);
        }
        return 0;
    }
    case WM_COMMAND: {
        int id = LOWORD(wp);
        if (id == ID_EXIT) { PostMessageW(hwnd, WM_CLOSE, 0, 0); return 0; }
        if (id == ID_PICK && !g_busy.load()) { pickPreset(); return 0; }
        if (id == ID_INJECT && !g_busy.load()) {
            g_busy.store(true);
            addLog(L"");
            addLog(L">> inyeccion");
            CreateThread(nullptr, 0, injectThread, nullptr, 0, nullptr);
            return 0;
        }
        return 0;
    }
    case WM_LOG: {
        auto* text = reinterpret_cast<std::wstring*>(lp);
        if (text) { addLog(*text); delete text; }
        return 0;
    }
    case WM_DONE: {
        g_busy.store(false);
        return 0;
    }
    case WM_CTLCOLORSTATIC: {
        HDC dc = (HDC)wp;
        SetBkMode(dc, TRANSPARENT);
        SetTextColor(dc, GetDlgCtrlID((HWND)lp) == ID_STATUS ? cref(kMuted) : cref(kText));
        return (LRESULT)g_bgBrush;
    }
    case WM_CTLCOLORLISTBOX: {
        HDC dc = (HDC)wp;
        SetBkColor(dc, cref(kPanel));
        SetTextColor(dc, cref(kText));
        return (LRESULT)g_panelBrush;
    }
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        HDC dc = BeginPaint(hwnd, &ps);
        RECT rc; GetClientRect(hwnd, &rc);
        FillRect(dc, &rc, g_bgBrush);

        RECT header{0, 0, rc.right, 132};
        FillRect(dc, &header, g_panelBrush);
        RECT accent{0, 130, rc.right, 132};
        FillRect(dc, &accent, g_accentBrush);

        RECT panel{32, 184, 904, 480};
        FillRect(dc, &panel, g_panelBrush);
        SelectObject(dc, g_linePen);
        MoveToEx(dc, panel.left, panel.top, nullptr);
        LineTo(dc, panel.right, panel.top);
        LineTo(dc, panel.right, panel.bottom);
        LineTo(dc, panel.left, panel.bottom);
        LineTo(dc, panel.left, panel.top);

        SelectObject(dc, g_fontBig);
        SetBkMode(dc, TRANSPARENT);
        SetTextColor(dc, cref(kText));
        RECT title{44, 44, 560, 92};
        DrawTextW(dc, L"FFLAGS INJECTOR", -1, &title, DT_LEFT | DT_VCENTER | DT_SINGLELINE);

        SelectObject(dc, g_font);
        SetTextColor(dc, cref(kAccent));
        RECT sub{46, 96, 300, 122};
        DrawTextW(dc, L"nada mas.", -1, &sub, DT_LEFT | DT_VCENTER | DT_SINGLELINE);

        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_NCHITTEST: {
        LRESULT hit = DefWindowProcW(hwnd, msg, wp, lp);
        if (hit == HTCLIENT) return HTCAPTION;
        return hit;
    }
    case WM_DESTROY:
        KillTimer(hwnd, ID_TIMER);
        if (g_font) DeleteObject(g_font);
        if (g_fontBig) DeleteObject(g_fontBig);
        if (g_fontMono) DeleteObject(g_fontMono);
        if (g_bgBrush) DeleteObject(g_bgBrush);
        if (g_panelBrush) DeleteObject(g_panelBrush);
        if (g_panel2Brush) DeleteObject(g_panel2Brush);
        if (g_accentBrush) DeleteObject(g_accentBrush);
        if (g_accent2Brush) DeleteObject(g_accent2Brush);
        if (g_linePen) DeleteObject(g_linePen);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

int selftest() {
    std::string dump;
    std::string url;
    std::string err = fetchDump(dump, url);
    if (!err.empty()) { std::printf("SELFTEST_FAIL fetch %s\n", err.c_str()); return 2; }
    std::string ver = dumpVersion(dump);
    auto names = dumpFlagNames(dump);
    std::wstring preset = defaultPresetPath();
    auto flags = loadPreset(preset);
    size_t ok = 0;
    for (const auto& f : flags) if (dumpHasFlag(names, f.name)) ok++;
    ClientInfo client = findRunningClient();
    std::wstring vdir = chooseVersionDir(client);
    std::printf("SELFTEST_OK dump=%s url=%s offsets=%zu flags=%zu/%zu versiondir=%s client_pid=%lu\n",
        ver.c_str(), url.c_str(), names.size(), ok, flags.size(),
        wideToUtf8(vdir).c_str(), (unsigned long)client.pid);
    return 0;
}

} // namespace

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, PWSTR, int) {
    int argc = 0;
    LPWSTR* argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (argc > 1 && wcscmp(argv[1], L"--selftest") == 0) return selftest();

    INITCOMMONCONTROLSEX icc{};
    icc.dwSize = sizeof(icc);
    icc.dwICC = ICC_STANDARD_CLASSES;
    InitCommonControlsEx(&icc);

    const wchar_t* cls = L"FFlagsLiteMinimal";
    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = wndProc;
    wc.hInstance = instance;
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.hbrBackground = g_bgBrush;
    wc.lpszClassName = cls;
    RegisterClassExW(&wc);

    HWND hwnd = CreateWindowExW(WS_EX_LAYERED, cls, L"FFLAGS INJECTOR",
        WS_POPUP | WS_VISIBLE | WS_CLIPCHILDREN,
        100, 100, 936, 568, nullptr, nullptr, instance, nullptr);
    if (!hwnd) return 1;
    SetLayeredWindowAttributes(hwnd, 0, 245, LWA_ALPHA);
    ShowWindow(hwnd, SW_SHOW);
    UpdateWindow(hwnd);

    MSG msg{};
    while (GetMessageW(&msg, nullptr, 0, 0)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    return 0;
}
