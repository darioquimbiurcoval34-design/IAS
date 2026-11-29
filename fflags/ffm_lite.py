#!/usr/bin/env python3
"""ffm_lite.py - minimal Roblox FastFlag injector derived from Roblox-Fastflag-Manager.

Two paths:
  * ClientAppSettings.json in each Roblox version directory (startup flags).
  * Live process writes at imtheo FFlags.hpp RVAs (bool/int/float/SSO string).

No GUI, no pywebview, no Pillow, no pystray, no updater, no bundled 1 MB header.
Stdlib only. Windows 11 + Python 3.10+.
"""

from __future__ import annotations

import argparse
import ctypes
import json
import os
import re
import struct
import subprocess
import sys
import tempfile
import time
import urllib.request
from ctypes import wintypes
from pathlib import Path
from typing import Any, Iterable

IS_WINDOWS = os.name == "nt"
APP_NAME = "ffm_lite"
MAX_BODY = 8 * 1024 * 1024
MIN_VALID_NAMES = 500
HTTP_TIMEOUT = 8
SSO_CAP = 15

OFFSET_URLS = (
    "https://dev.imtheo.lol/Offsets/FFlags.hpp",
    "https://offsets.imtheo.lol/FFlags.hpp",
    "https://offsets.ntgetwritewatch.workers.dev/FFlags.hpp",
    "https://raw.githubusercontent.com/4anti/Roblox-Fastflag-Manager/main/data/FFlags.hpp",
)

PREFIX_TYPES = (
    ("DFFlag", "bool"),
    ("SFFlag", "bool"),
    ("FFlag", "bool"),
    ("GFFlag", "bool"),
    ("DFInt", "int"),
    ("SFInt", "int"),
    ("FInt", "int"),
    ("DFLog", "int"),
    ("FLog", "int"),
    ("DFFloat", "float"),
    ("SFFloat", "float"),
    ("FFloat", "float"),
    ("DFString", "string"),
    ("SFString", "string"),
    ("FString", "string"),
)
PREFIXES = tuple(p for p, _ in PREFIX_TYPES)

RX_VERSION = re.compile(rb'Roblox Version\s*:\s*(version-[0-9a-fA-F]+)|ClientVersion\s*=\s*"(version-[^"]+)"')
RX_UINTPTR = re.compile(rb'(?:inline\s+constexpr\s+)?uintptr_t\s+([A-Za-z_][A-Za-z0-9_]{0,127})\s*=\s*0x([0-9a-fA-F]{1,8})')

PROCESS_VM_OPERATION = 0x0008
PROCESS_VM_READ = 0x0010
PROCESS_VM_WRITE = 0x0020
PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
PROCESS_ACCESS_STEALTH = PROCESS_VM_READ | PROCESS_VM_WRITE | PROCESS_VM_OPERATION
TH32CS_SNAPPROCESS = 0x00000002
TH32CS_SNAPMODULE = 0x00000008
TH32CS_SNAPMODULE32 = 0x00000010
INVALID_HANDLE_VALUE = ctypes.c_void_p(-1).value
PAGE_READWRITE = 0x04
PAGE_EXECUTE_READWRITE = 0x40

if IS_WINDOWS:
    K32 = ctypes.WinDLL("kernel32", use_last_error=True)
    NTDLL = ctypes.WinDLL("ntdll", use_last_error=True)
    USER32 = ctypes.WinDLL("user32", use_last_error=True)

    K32.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    K32.OpenProcess.restype = wintypes.HANDLE
    K32.CloseHandle.argtypes = [wintypes.HANDLE]
    K32.CloseHandle.restype = wintypes.BOOL
    K32.QueryFullProcessImageNameW.argtypes = [
        wintypes.HANDLE, wintypes.DWORD, wintypes.LPWSTR, ctypes.POINTER(wintypes.DWORD)
    ]
    K32.QueryFullProcessImageNameW.restype = wintypes.BOOL
    K32.CreateToolhelp32Snapshot.argtypes = [wintypes.DWORD, wintypes.DWORD]
    K32.CreateToolhelp32Snapshot.restype = wintypes.HANDLE
    K32.Process32FirstW.argtypes = [wintypes.HANDLE, ctypes.c_void_p]
    K32.Process32FirstW.restype = wintypes.BOOL
    K32.Process32NextW.argtypes = [wintypes.HANDLE, ctypes.c_void_p]
    K32.Process32NextW.restype = wintypes.BOOL
    K32.Module32FirstW.argtypes = [wintypes.HANDLE, ctypes.c_void_p]
    K32.Module32FirstW.restype = wintypes.BOOL
    K32.Module32NextW.argtypes = [wintypes.HANDLE, ctypes.c_void_p]
    K32.Module32NextW.restype = wintypes.BOOL
    K32.VirtualProtectEx.argtypes = [
        wintypes.HANDLE, ctypes.c_void_p, ctypes.c_size_t, wintypes.DWORD, ctypes.POINTER(wintypes.DWORD)
    ]
    K32.VirtualProtectEx.restype = wintypes.BOOL
    K32.WriteProcessMemory.argtypes = [
        wintypes.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_size_t)
    ]
    K32.WriteProcessMemory.restype = wintypes.BOOL

    NTDLL.NtReadVirtualMemory.argtypes = [
        wintypes.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_size_t)
    ]
    NTDLL.NtReadVirtualMemory.restype = ctypes.c_long
    NTDLL.NtWriteVirtualMemory.argtypes = [
        wintypes.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_size_t)
    ]
    NTDLL.NtWriteVirtualMemory.restype = ctypes.c_long
else:
    K32 = NTDLL = USER32 = None


class PROCESSENTRY32W(ctypes.Structure):
    _fields_ = [
        ("dwSize", wintypes.DWORD),
        ("cntUsage", wintypes.DWORD),
        ("th32ProcessID", wintypes.DWORD),
        ("th32DefaultHeapID", ctypes.c_size_t),
        ("th32ModuleID", wintypes.DWORD),
        ("cntThreads", wintypes.DWORD),
        ("th32ParentProcessID", wintypes.DWORD),
        ("pcPriClassBase", ctypes.c_long),
        ("dwFlags", wintypes.DWORD),
        ("szExeFile", wintypes.WCHAR * 260),
    ]


class MODULEENTRY32W(ctypes.Structure):
    _fields_ = [
        ("dwSize", wintypes.DWORD),
        ("th32ModuleID", wintypes.DWORD),
        ("th32ProcessID", wintypes.DWORD),
        ("GlblcntUsage", wintypes.DWORD),
        ("ProccntUsage", wintypes.DWORD),
        ("modBaseAddr", ctypes.POINTER(ctypes.c_byte)),
        ("modBaseSize", wintypes.DWORD),
        ("hModule", wintypes.HMODULE),
        ("szModule", wintypes.WCHAR * 256),
        ("szExePath", wintypes.WCHAR * 260),
    ]


class InjectError(RuntimeError):
    pass


def log(message: str, verbose: bool = True) -> None:
    if verbose:
        print(message, flush=True)


def require_windows() -> None:
    if not IS_WINDOWS or K32 is None:
        raise InjectError("live process work requires Windows")


def clean_name(name: str) -> str:
    for prefix in sorted(PREFIXES, key=len, reverse=True):
        if name.startswith(prefix):
            return name[len(prefix):]
    return name


def infer_type(name: str, value: Any) -> str:
    for prefix, ftype in PREFIX_TYPES:
        if name.startswith(prefix):
            return ftype
    text = str(value).strip().lower()
    if text in ("true", "false", "yes", "no"):
        return "bool"
    try:
        if "." in text:
            float(text)
            return "float"
        int(text)
        return "int"
    except ValueError:
        return "string"


def aliases_for(name: str) -> set[str]:
    base = clean_name(name)
    out = {name, base}
    for prefix in PREFIXES:
        out.add(prefix + base)
    return out


def json_value(value: Any) -> str:
    if isinstance(value, bool):
        return "True" if value else "False"
    if value is None:
        return ""
    return str(value)


def load_flags(path: Path, overrides: Iterable[str]) -> dict[str, Any]:
    if not path.is_file():
        raise InjectError(f"config not found: {path}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise InjectError(f"config read failed: {exc}") from exc
    raw = data.get("flags", data) if isinstance(data, dict) else None
    if not isinstance(raw, dict) or not raw:
        raise InjectError("config must contain a non-empty flag object")

    flags: dict[str, Any] = {}
    for key, value in raw.items():
        if not isinstance(key, str) or not key or len(key) > 160:
            raise InjectError(f"invalid flag name: {key!r}")
        flags[key] = value

    for item in overrides:
        if "=" not in item:
            raise InjectError(f"override needs NAME=VALUE: {item!r}")
        key, value = item.split("=", 1)
        try:
            flags[key] = json.loads(value)
        except json.JSONDecodeError:
            flags[key] = value
    return flags


# ---------------------------------------------------------------- offsets

def cache_path() -> Path:
    base = os.environ.get("LOCALAPPDATA") or str(Path.home() / ".ffm_lite")
    return Path(base) / APP_NAME / "offsets_min.json"


def fetch_body(url: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": f"{APP_NAME}/1.0"})
    try:
        with urllib.request.urlopen(request, timeout=HTTP_TIMEOUT) as response:
            body = response.read(MAX_BODY + 1)
    except Exception as exc:
        curl = "curl.exe" if IS_WINDOWS else "curl"
        try:
            proc = subprocess.run(
                [curl, "-fsSL", "--max-time", str(HTTP_TIMEOUT), url],
                capture_output=True,
                timeout=HTTP_TIMEOUT + 4,
                check=False,
            )
        except (OSError, subprocess.SubprocessError) as curl_exc:
            raise InjectError(f"offset fetch failed: {exc}; curl failed: {curl_exc}") from exc
        if proc.returncode != 0:
            raise InjectError(f"offset fetch failed: {exc}; curl rc={proc.returncode}")
        body = proc.stdout[: MAX_BODY + 1]
    if len(body) > MAX_BODY:
        raise InjectError(f"offset body too large: {len(body)}")
    return body


def parse_offsets(body: bytes, flags: dict[str, Any]) -> tuple[str | None, dict[str, dict[str, Any]]]:
    version_match = RX_VERSION.search(body[:65536])
    source_version = None
    if version_match:
        source_version = (version_match.group(1) or version_match.group(2)).decode("ascii", "ignore")

    found: dict[str, int] = {}
    for name_bytes, hex_bytes in RX_UINTPTR.findall(body):
        try:
            found[name_bytes.decode("ascii")] = int(hex_bytes, 16)
        except (UnicodeDecodeError, ValueError):
            continue
    if len(found) < MIN_VALID_NAMES:
        raise InjectError(f"offset body parsed only {len(found)} names")

    resolved: dict[str, dict[str, Any]] = {}
    for name, value in flags.items():
        ident = None
        for alias in aliases_for(name):
            if alias in found:
                ident = alias
                break
        if ident is None:
            continue
        rva = found[ident]
        if not 0x100000 <= rva <= 0x10000000:
            continue
        resolved[name] = {
            "ident": ident,
            "rva": f"0x{rva:X}",
            "type": infer_type(name, value),
        }
    return source_version, resolved


def read_cache(names: Iterable[str], running_version: str) -> dict[str, dict[str, Any]]:
    path = cache_path()
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    if data.get("source_version") != running_version:
        return {}
    cached = data.get("flags", {})
    if not isinstance(cached, dict):
        return {}
    out: dict[str, dict[str, Any]] = {}
    for name in names:
        item = cached.get(name)
        if isinstance(item, dict) and isinstance(item.get("rva"), str):
            out[name] = item
    return out


def write_cache(source_version: str | None, resolved: dict[str, dict[str, Any]]) -> None:
    if not resolved:
        return
    path = cache_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "schema": 1,
        "source_version": source_version,
        "generated_at": int(time.time()),
        "flags": resolved,
    }
    fd, tmp_name = tempfile.mkstemp(prefix="offsets_min.", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, indent=2)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp_name, path)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass


def resolve_offsets(
    flags: dict[str, Any], running_version: str, refresh: bool
) -> tuple[str | None, dict[str, dict[str, Any]], str]:
    if not refresh:
        cached = read_cache(flags.keys(), running_version)
        if cached:
            return running_version, cached, "cache"

    last_error = ""
    for url in OFFSET_URLS:
        try:
            body = fetch_body(url)
            source_version, resolved = parse_offsets(body, flags)
            write_cache(source_version, resolved)
            source = url.rsplit("/", 1)[-1] + f" ({source_version or 'no-version'})"
            return source_version, resolved, source
        except InjectError as exc:
            last_error = str(exc)
            continue
    raise InjectError(f"no offset source usable: {last_error}")


# ---------------------------------------------------------------- process

def snapshot_processes() -> list[PROCESSENTRY32W]:
    require_windows()
    snap = K32.CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0)
    if snap in (0, INVALID_HANDLE_VALUE):
        raise InjectError(f"CreateToolhelp32Snapshot failed: {ctypes.get_last_error()}")
    entries: list[PROCESSENTRY32W] = []
    try:
        entry = PROCESSENTRY32W()
        entry.dwSize = ctypes.sizeof(entry)
        if K32.Process32FirstW(snap, ctypes.byref(entry)):
            while True:
                entries.append(entry)
                if not K32.Process32NextW(snap, ctypes.byref(entry)):
                    break
    finally:
        K32.CloseHandle(snap)
    return entries


def snapshot_modules(pid: int) -> list[MODULEENTRY32W]:
    require_windows()
    flags = TH32CS_SNAPMODULE | TH32CS_SNAPMODULE32
    snap = K32.CreateToolhelp32Snapshot(flags, pid)
    if snap in (0, INVALID_HANDLE_VALUE):
        raise InjectError(f"module snapshot failed for pid {pid}")
    entries: list[MODULEENTRY32W] = []
    try:
        entry = MODULEENTRY32W()
        entry.dwSize = ctypes.sizeof(entry)
        if K32.Module32FirstW(snap, ctypes.byref(entry)):
            while True:
                entries.append(entry)
                if not K32.Module32NextW(snap, ctypes.byref(entry)):
                    break
    finally:
        K32.CloseHandle(snap)
    return entries


def module_info(pid: int) -> tuple[int, str]:
    for module in snapshot_modules(pid):
        if module.szModule.lower() == "robloxplayerbeta.exe":
            base = ctypes.cast(module.modBaseAddr, ctypes.c_void_p).value or 0
            return base, module.szExePath
    return 0, ""


def find_client(preferred_pid: int) -> tuple[int, str, str]:
    require_windows()
    matches: list[int] = []
    for entry in snapshot_processes():
        if entry.szExeFile.lower() == "robloxplayerbeta.exe":
            matches.append(entry.th32ProcessID)

    if preferred_pid:
        if preferred_pid not in matches:
            raise InjectError(f"pid {preferred_pid} is not a RobloxPlayerBeta process")
        pids = [preferred_pid]
    else:
        pids = matches
    if not pids:
        raise InjectError("no running RobloxPlayerBeta process found")

    for pid in pids:
        base, path = module_info(pid)
        if not path:
            handle = K32.OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, pid)
            if handle:
                buffer = ctypes.create_unicode_buffer(32768)
                size = wintypes.DWORD(len(buffer))
                if K32.QueryFullProcessImageNameW(handle, 0, buffer, ctypes.byref(size)):
                    path = buffer.value
                K32.CloseHandle(handle)
        if path:
            return pid, path, Path(path).parent.name
    raise InjectError("found Roblox process but could not resolve its image path")


def open_process(pid: int) -> wintypes.HANDLE:
    require_windows()
    for access in (PROCESS_ACCESS_STEALTH, PROCESS_ACCESS_STEALTH | PROCESS_QUERY_LIMITED_INFORMATION):
        handle = K32.OpenProcess(access, False, pid)
        if handle:
            return handle
    raise InjectError(f"OpenProcess failed for pid {pid} (winerr {ctypes.get_last_error()})")


def read_memory(handle: wintypes.HANDLE, address: int, size: int) -> bytes | None:
    require_windows()
    buffer = ctypes.create_string_buffer(size)
    read = ctypes.c_size_t(0)
    status = NTDLL.NtReadVirtualMemory(
        handle, ctypes.c_void_p(address), buffer, ctypes.c_size_t(size), ctypes.byref(read)
    )
    if status == 0 and read.value == size:
        return buffer.raw
    return None


def write_memory(handle: wintypes.HANDLE, address: int, data: bytes) -> str:
    require_windows()
    size = len(data)
    buffer = ctypes.create_string_buffer(data)
    written = ctypes.c_size_t(0)
    status = NTDLL.NtWriteVirtualMemory(
        handle, ctypes.c_void_p(address), buffer, ctypes.c_size_t(size), ctypes.byref(written)
    )
    if status == 0 and written.value == size:
        return "NtWrite"

    for protect in (PAGE_READWRITE, PAGE_EXECUTE_READWRITE):
        old = wintypes.DWORD(0)
        if not K32.VirtualProtectEx(
            handle, ctypes.c_void_p(address), ctypes.c_size_t(size), protect, ctypes.byref(old)
        ):
            continue
        wpm_written = ctypes.c_size_t(0)
        ok = K32.WriteProcessMemory(
            handle, ctypes.c_void_p(address), buffer, ctypes.c_size_t(size), ctypes.byref(wpm_written)
        )
        restored = wintypes.DWORD(0)
        K32.VirtualProtectEx(
            handle, ctypes.c_void_p(address), ctypes.c_size_t(size), old.value, ctypes.byref(restored)
        )
        if ok and wpm_written.value == size:
            return f"VirtualProtect+WriteProcessMemory(0x{protect:X})"
    raise InjectError(f"write failed at 0x{address:X} (NtStatus 0x{status & 0xFFFFFFFF:08X})")


def pack_value(ftype: str, value: Any) -> bytes:
    if ftype == "bool":
        text = str(value).strip().lower()
        if text not in ("true", "false", "1", "0", "yes", "no"):
            raise InjectError(f"invalid bool value: {value!r}")
        return struct.pack("<B", int(text in ("true", "1", "yes")))
    if ftype == "int":
        try:
            number = int(str(value), 0) if str(value).strip().lower().startswith(("0x", "-0x")) else int(str(value))
        except ValueError as exc:
            raise InjectError(f"invalid int value: {value!r}") from exc
        return struct.pack("<i", max(-2147483648, min(2147483647, number)))
    if ftype == "float":
        try:
            return struct.pack("<f", float(value))
        except ValueError as exc:
            raise InjectError(f"invalid float value: {value!r}") from exc
    if ftype == "string":
        raw = str(value).encode("utf-8")
        if len(raw) > SSO_CAP:
            raise InjectError(f"string longer than {SSO_CAP} bytes is JSON-only: {len(raw)}")
        obj = raw + b"\x00" * (16 - len(raw))
        obj += struct.pack("<Q", len(raw))
        obj += struct.pack("<Q", SSO_CAP)
        return obj
    raise InjectError(f"unsupported flag type: {ftype}")


# ---------------------------------------------------------------- json

def version_dirs() -> list[Path]:
    local = Path(os.environ.get("LOCALAPPDATA") or (Path.home() / "AppData" / "Local"))
    roots = [
        local / "Roblox" / "Versions",
        local / "Bloxstrap" / "Versions",
        local / "Voidstrap" / "RblxVersions",
        local / "Fishstrap" / "Versions",
        local / "Froststrap" / "Versions",
        local / "Plexity" / "Versions",
    ]
    out: list[Path] = []
    for root in roots:
        if not root.is_dir():
            continue
        for child in root.iterdir():
            if child.is_dir() and (
                (child / "RobloxPlayerBeta.exe").is_file() or (child / "RobloxPlayer.exe").is_file()
            ):
                out.append(child)
    return out


def atomic_json_write(path: Path, payload: dict[str, str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix="ClientAppSettings.", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, indent=4)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp_name, path)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass


def write_startup_flags(
    flags: dict[str, Any], running_dir: Path | None, all_versions: bool, replace: bool, verbose: bool
) -> list[Path]:
    payload = {name: json_value(value) for name, value in flags.items()}
    dirs = version_dirs()
    dirs.sort(key=lambda item: item.stat().st_mtime, reverse=True)
    targets: list[Path] = []
    if running_dir is not None and running_dir.is_dir():
        targets.append(running_dir)
    if all_versions:
        for item in dirs:
            if item not in targets:
                targets.append(item)
    elif not targets and dirs:
        targets.append(dirs[0])
    if not targets:
        raise InjectError("no Roblox version directory found")

    written: list[Path] = []
    for vdir in targets:
        settings = vdir / "ClientSettings" / "ClientAppSettings.json"
        final = dict(payload)
        if not replace and settings.is_file():
            try:
                existing = json.loads(settings.read_text(encoding="utf-8"))
                if isinstance(existing, dict):
                    final = {**existing, **payload}
            except (OSError, json.JSONDecodeError):
                pass
        atomic_json_write(settings, final)
        try:
            check = json.loads(settings.read_text(encoding="utf-8"))
            verified = all(check.get(name) == value for name, value in payload.items())
        except (OSError, json.JSONDecodeError):
            verified = False
        if not verified:
            raise InjectError(f"JSON readback failed in {settings}")
        written.append(settings)
        log(f"[json] {settings} ({len(payload)} flags)", verbose)
    return written


# ---------------------------------------------------------------- live

def apply_live_flags(
    flags: dict[str, Any],
    resolved: dict[str, dict[str, Any]],
    pid: int,
    base: int,
    verbose: bool,
) -> None:
    handle = open_process(pid)
    try:
        applied = 0
        json_only = 0
        failed = 0
        for name, value in flags.items():
            item = resolved.get(name)
            if not item:
                log(f"[skip] {name}: no RVA in offset dump", verbose)
                failed += 1
                continue
            ftype = item.get("type") or infer_type(name, value)
            try:
                data = pack_value(ftype, value)
            except InjectError as exc:
                log(f"[json-only] {name}: {exc}", verbose)
                json_only += 1
                continue
            address = base + int(item["rva"], 16)
            try:
                method = write_memory(handle, address, data)
                check = read_memory(handle, address, len(data))
                if check != data:
                    raise InjectError("readback mismatch")
                log(f"[live] {name} = {value} ({ftype}, {method}, 0x{address:X})", verbose)
                applied += 1
            except InjectError as exc:
                log(f"[json-only] {name}: {exc}", verbose)
                json_only += 1
        log(f"[=] live: {applied} applied, {json_only} json-only, {failed} unresolved", verbose)
    finally:
        K32.CloseHandle(handle)


# ---------------------------------------------------------------- cli

def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Lightweight Roblox FastFlag injector")
    parser.add_argument("--config", type=Path, default=Path(__file__).with_name("fflags.json"))
    parser.add_argument("--pid", type=int, default=0, help="target RobloxPlayerBeta PID")
    parser.add_argument("--no-json", action="store_true", help="skip ClientAppSettings.json writes")
    parser.add_argument("--no-memory", action="store_true", help="skip live process writes")
    parser.add_argument("--all-versions", action="store_true", help="write JSON to every detected version")
    parser.add_argument("--replace", action="store_true", help="overwrite ClientAppSettings.json instead of merging")
    parser.add_argument("--refresh-offsets", action="store_true", help="ignore cached offsets")
    parser.add_argument("--force-memory", action="store_true", help="allow live writes despite offset build mismatch")
    parser.add_argument("--dry-run", action="store_true", help="resolve and print the plan without writing")
    parser.add_argument("--quiet", action="store_true")
    parser.add_argument("overrides", nargs="*", help="NAME=VALUE overrides")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    verbose = not args.quiet
    try:
        flags = load_flags(args.config, args.overrides)
        log(f"[flags] loaded {len(flags)} from {args.config}", verbose)

        pid = 0
        running_dir: Path | None = None
        running_version = ""
        base = 0
        if not args.no_memory:
            pid, exe_path, running_version = find_client(args.pid)
            base, _ = module_info(pid)
            running_dir = Path(exe_path).parent
            log(f"[process] pid={pid} build={running_version} base=0x{base:X}", verbose)

        if args.no_json:
            json_targets: list[Path] = []
        elif args.dry_run:
            json_targets = [running_dir / "ClientSettings" / "ClientAppSettings.json"] if running_dir else []
            log(f"[dry] would write {len(json_targets)} JSON file(s)", verbose)
        else:
            json_targets = write_startup_flags(flags, running_dir, args.all_versions, args.replace, verbose)

        if args.no_memory:
            return 0

        source_version, resolved, source = resolve_offsets(flags, running_version, args.refresh_offsets)
        log(f"[offsets] source={source} resolved={len(resolved)}/{len(flags)}", verbose)

        if source_version and running_version and source_version != running_version and not args.force_memory:
            log(f"[skip] live writes blocked: dump {source_version} != running {running_version}; JSON path applied", verbose)
            return 0
        if not resolved:
            log("[skip] live writes blocked: no requested flag has an RVA; JSON path applied", verbose)
            return 0
        if args.dry_run:
            for name, item in resolved.items():
                log(f"[dry] {name}: base+{item['rva']} -> 0x{base + int(item['rva'], 16):X}", verbose)
            return 0
        if not base:
            raise InjectError("could not resolve RobloxPlayerBeta base address")
        apply_live_flags(flags, resolved, pid, base, verbose)
        log(f"[done] JSON files: {len(json_targets)}", verbose)
        return 0
    except InjectError as exc:
        print(f"[error] {exc}", file=sys.stderr, flush=True)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
