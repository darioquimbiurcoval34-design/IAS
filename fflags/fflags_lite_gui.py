#!/usr/bin/env python3
"""FFlags Lite GUI - native Tkinter interface for the lightweight FFlag injector.

No WebView2, no browser engine, no pywebview, no Pillow, no pystray.
The GUI only edits JSON and calls ffm_lite.py, which owns disk writes and live writes.
"""

from __future__ import annotations

import contextlib
import ctypes
import json
import queue
import sys
import threading
import traceback
from pathlib import Path
from typing import Any

import tkinter as tk
from tkinter import filedialog, messagebox, ttk

import ffm_lite as core

APP_TITLE = "FFlags Lite - Blox Fruits FPS"
DEFAULT_FPS = 240

DEFAULT_DOCUMENT = {
    "_preset": "Blox Fruits - gray sky, solid/flat textures, low FX, high FPS",
    "_generated_for": "version-2c6fd5e09aaf4cfa",
    "flags": {
        "FFlagDebugSkyGray": True,
        "FFlagDebugForceAnisoOff": True,
        "FFlagDebugTextureManagerSkipMips": True,
        "FFlagDebugLimitMinTextureResolutionWhenSkipMips": True,
        "DFIntDebugAdditionalNumberOfMipsToSkipForNonAlbedoTextures": 2,
        "FFlagTM2SkipMipsForUnstreamable2": True,
        "FFlagTextureManager2ReduceMipsWatch": True,
        "FFlagRenderClampInvisibleFogColor": True,
        "FFlagRenderConstantFogAtLowQL3": True,
        "FFlagFRMDisableCloudsAtLowQL": True,
        "FFlagDebugRenderTerrainShadow": False,
        "FFlagRenderShadowResolutionScaling": True,
        "FFlagRenderShadowResolutionQualityByRam": True,
        "FFlagFRMUseGlobalParticleCountBudget": True,
        "FFlagFRMUseParticleCountBudget": True,
        "FFlagFRMParticleScalabilityImprovements": True,
        "DFIntFRMParticleBudgetMaxLerp": 25,
        "DFIntFRMGlobalParticleBudgetMaxLerp": 25,
        "DFIntRenderGrassDensityMax": 20,
        "FFlagGrassGPUDensityCull": True,
        "DFIntTaskSchedulerTargetFps": DEFAULT_FPS,
        "DFIntApplicationFrameRate": DEFAULT_FPS,
        "FFlagAuroraLimit60HzRenderSim": False,
        "FIntRobloxGuiBlurIntensity": 0,
        "FFlagRenderMeshDecalKeepLod0Only": True,
        "FFlagCreateDecalAsyncEnabled": True,
    },
}


def resource_path(name: str) -> Path:
    if getattr(sys, "frozen", False):
        base = Path(getattr(sys, "_MEIPASS", Path(sys.executable).parent))
    else:
        base = Path(__file__).resolve().parent
    return base / name


def load_default_document() -> dict[str, Any]:
    candidate = resource_path("fflags_bloxfruits_fps.json")
    if candidate.is_file():
        try:
            data = json.loads(candidate.read_text(encoding="utf-8"))
            if isinstance(data, dict) and isinstance(data.get("flags"), dict):
                return data
        except (OSError, json.JSONDecodeError):
            pass
    return json.loads(json.dumps(DEFAULT_DOCUMENT))


def parse_document(text: str) -> tuple[dict[str, Any], dict[str, Any]]:
    data = json.loads(text)
    if not isinstance(data, dict):
        raise ValueError("JSON root must be an object")
    flags = data.get("flags", data)
    if not isinstance(flags, dict) or not flags:
        raise ValueError("JSON must contain a non-empty 'flags' object")
    for name, value in flags.items():
        if not isinstance(name, str) or not name or len(name) > 160:
            raise ValueError(f"invalid flag name: {name!r}")
        if not isinstance(value, (bool, int, float, str)) and value is not None:
            raise ValueError(f"invalid value for {name}: {value!r}")
    return data, flags


def dumps_document(data: dict[str, Any]) -> str:
    return json.dumps(data, indent=2, ensure_ascii=False)


class QueueWriter:
    def __init__(self, q: "queue.Queue[tuple[str, str]]") -> None:
        self.q = q
        self.buffer = ""

    def write(self, text: str) -> None:
        self.buffer += text
        while "\n" in self.buffer:
            line, self.buffer = self.buffer.split("\n", 1)
            if line.strip():
                self.q.put(("log", line.rstrip()))

    def flush(self) -> None:
        if self.buffer.strip():
            self.q.put(("log", self.buffer.rstrip()))
        self.buffer = ""


class App:
    def __init__(self) -> None:
        self.root = tk.Tk()
        self.root.title(APP_TITLE)
        self.root.geometry("980x700")
        self.root.minsize(860, 620)
        self.root.configure(bg="#101216")

        try:
            ctypes.windll.shcore.SetProcessDpiAwareness(1)
        except Exception:
            pass

        self.q: "queue.Queue[tuple[str, str]]" = queue.Queue()
        self.busy = False
        self.default_document = load_default_document()

        self.status_var = tk.StringVar(value="listo")
        self.pid_var = tk.StringVar(value="0")
        self.fps_var = tk.StringVar(value=str(DEFAULT_FPS))
        self.mode_vars = {
            "write_json": tk.BooleanVar(value=True),
            "live": tk.BooleanVar(value=True),
            "all_versions": tk.BooleanVar(value=False),
            "merge": tk.BooleanVar(value=True),
            "refresh": tk.BooleanVar(value=False),
            "force": tk.BooleanVar(value=False),
        }

        self._build_style()
        self._build_ui()
        self._set_document(self.default_document)
        self.root.after(80, self._pump)

    def _build_style(self) -> None:
        style = ttk.Style()
        try:
            style.theme_use("clam")
        except tk.TclError:
            pass
        style.configure("TFrame", background="#101216")
        style.configure("TLabel", background="#101216", foreground="#d8dde6")
        style.configure("TLabelFrame", background="#151920", foreground="#d8dde6")
        style.configure("TLabelFrame.Label", background="#151920", foreground="#8fd6ff")
        style.configure("TButton", background="#242a34", foreground="#e8edf5", padding=6)
        style.map("TButton", background=[("active", "#30394a")])
        style.configure("TCheckbutton", background="#101216", foreground="#d8dde6")
        style.configure("TCombobox", fieldbackground="#242a34", background="#242a34", foreground="#e8edf5")
        style.configure("TEntry", fieldbackground="#242a34", foreground="#e8edf5")

    def _build_ui(self) -> None:
        header = ttk.Frame(self.root, padding=(14, 12, 14, 8))
        header.pack(fill="x")

        title = ttk.Label(
            header,
            text=APP_TITLE,
            font=("Segoe UI", 16, "bold"),
            foreground="#8fd6ff",
        )
        title.pack(anchor="w")

        subtitle = ttk.Label(
            header,
            text="Tkinter nativo, sin WebView2. Escribe ClientAppSettings.json y aplica RVAs en vivo.",
        )
        subtitle.pack(anchor="w", pady=(2, 0))

        status = ttk.Label(header, textvariable=self.status_var, foreground="#77e6a1")
        status.pack(anchor="w", pady=(4, 0))

        main = ttk.Frame(self.root, padding=(14, 4, 14, 14))
        main.pack(fill="both", expand=True)

        controls = ttk.LabelFrame(main, text="Controles", padding=10)
        controls.pack(fill="x")

        controls.columnconfigure(1, weight=1)
        controls.columnconfigure(3, weight=1)

        ttk.Label(controls, text="Preset").grid(row=0, column=0, sticky="w", padx=(0, 8), pady=4)
        self.preset_var = tk.StringVar(value="Blox Fruits - FPS / cielo gris / texturas solidas")
        preset = ttk.Combobox(
            controls,
            textvariable=self.preset_var,
            state="readonly",
            values=(
                "Blox Fruits - FPS / cielo gris / texturas solidas",
                "Vacio",
            ),
        )
        preset.grid(row=0, column=1, sticky="ew", pady=4)
        ttk.Button(controls, text="Cargar preset", command=self.on_load_preset).grid(
            row=0, column=2, sticky="ew", padx=(8, 0), pady=4
        )

        ttk.Label(controls, text="FPS target").grid(row=0, column=3, sticky="w", padx=(16, 8), pady=4)
        fps = tk.Spinbox(
            controls,
            from_=30,
            to=500,
            increment=10,
            textvariable=self.fps_var,
            width=8,
            bg="#242a34",
            fg="#e8edf5",
            relief="flat",
        )
        fps.grid(row=0, column=4, sticky="w", pady=4)
        ttk.Button(controls, text="Poner FPS", command=self.on_apply_fps).grid(
            row=0, column=5, sticky="ew", padx=(8, 0), pady=4
        )

        ttk.Label(controls, text="PID (0 = auto)").grid(row=1, column=0, sticky="w", padx=(0, 8), pady=4)
        pid = tk.Spinbox(
            controls,
            from_=0,
            to=999999,
            textvariable=self.pid_var,
            width=10,
            bg="#242a34",
            fg="#e8edf5",
            relief="flat",
        )
        pid.grid(row=1, column=1, sticky="w", pady=4)

        checks = ttk.Frame(controls)
        checks.grid(row=1, column=2, columnspan=4, sticky="w", pady=4)
        ttk.Checkbutton(checks, text="JSON", variable=self.mode_vars["write_json"]).pack(side="left", padx=(0, 10))
        ttk.Checkbutton(checks, text="Memoria", variable=self.mode_vars["live"]).pack(side="left", padx=(0, 10))
        ttk.Checkbutton(checks, text="Todas las versiones", variable=self.mode_vars["all_versions"]).pack(
            side="left", padx=(0, 10)
        )
        ttk.Checkbutton(checks, text="Merge", variable=self.mode_vars["merge"]).pack(side="left", padx=(0, 10))
        ttk.Checkbutton(checks, text="Refrescar RVAs", variable=self.mode_vars["refresh"]).pack(
            side="left", padx=(0, 10)
        )
        ttk.Checkbutton(checks, text="Forzar live", variable=self.mode_vars["force"]).pack(side="left")

        actions = ttk.Frame(controls)
        actions.grid(row=2, column=0, columnspan=6, sticky="ew", pady=(10, 0))
        self.btn_apply = ttk.Button(actions, text="Aplicar seleccion", command=self.on_apply)
        self.btn_apply.pack(side="left", padx=(0, 8))
        self.btn_json = ttk.Button(actions, text="Solo JSON", command=lambda: self.on_apply("json"))
        self.btn_json.pack(side="left", padx=(0, 8))
        self.btn_live = ttk.Button(actions, text="Solo memoria", command=lambda: self.on_apply("live"))
        self.btn_live.pack(side="left", padx=(0, 8))
        self.btn_offsets = ttk.Button(actions, text="Verificar RVAs", command=lambda: self.on_apply("offsets"))
        self.btn_offsets.pack(side="left", padx=(0, 8))
        ttk.Button(actions, text="Abrir JSON", command=self.on_open).pack(side="left", padx=(0, 8))
        ttk.Button(actions, text="Guardar JSON", command=self.on_save).pack(side="left")

        editor = ttk.LabelFrame(main, text="Flags JSON", padding=8)
        editor.pack(fill="both", expand=True, pady=(10, 8))

        self.text = tk.Text(
            editor,
            bg="#0c0f14",
            fg="#d8dde6",
            insertbackground="#8fd6ff",
            font=("Consolas", 10),
            relief="flat",
            wrap="none",
        )
        text_scroll = ttk.Scrollbar(editor, orient="vertical", command=self.text.yview)
        self.text.configure(yscrollcommand=text_scroll.set)
        self.text.pack(side="left", fill="both", expand=True)
        text_scroll.pack(side="right", fill="y")

        log_frame = ttk.LabelFrame(main, text="Salida", padding=8)
        log_frame.pack(fill="both", expand=False)

        self.log = tk.Text(
            log_frame,
            height=12,
            bg="#080a0e",
            fg="#9be7b2",
            font=("Consolas", 9),
            relief="flat",
            state="disabled",
            wrap="word",
        )
        log_scroll = ttk.Scrollbar(log_frame, orient="vertical", command=self.log.yview)
        self.log.configure(yscrollcommand=log_scroll.set)
        self.log.pack(side="left", fill="both", expand=True)
        log_scroll.pack(side="right", fill="y")

    def _set_document(self, data: dict[str, Any]) -> None:
        self.text.delete("1.0", "end")
        self.text.insert("1.0", dumps_document(data))
        flags = data.get("flags", {})
        fps = flags.get("DFIntTaskSchedulerTargetFps", DEFAULT_FPS)
        self.fps_var.set(str(fps))

    def _current_document(self) -> tuple[dict[str, Any], dict[str, Any]]:
        return parse_document(self.text.get("1.0", "end").strip())

    def _log(self, line: str) -> None:
        self.log.configure(state="normal")
        self.log.insert("end", line + "\n")
        self.log.see("end")
        self.log.configure(state="disabled")

    def _set_busy(self, busy: bool) -> None:
        self.busy = busy
        state = "disabled" if busy else "normal"
        for button in (self.btn_apply, self.btn_json, self.btn_live, self.btn_offsets):
            button.configure(state=state)

    def _pump(self) -> None:
        while True:
            try:
                kind, payload = self.q.get_nowait()
            except queue.Empty:
                break

            if kind == "log":
                self._log(payload)
            elif kind == "status":
                self.status_var.set(payload)
            elif kind == "done":
                self.status_var.set(payload)
                self._set_busy(False)
            elif kind == "error":
                self.status_var.set("error")
                self._set_busy(False)
                self._log(payload)
                messagebox.showerror(APP_TITLE, payload, parent=self.root)

        self.root.after(80, self._pump)

    def on_load_preset(self) -> None:
        if "Vacio" in self.preset_var.get():
            data: dict[str, Any] = {"flags": {}}
        else:
            data = json.loads(json.dumps(self.default_document))
        self._set_document(data)
        self.status_var.set("preset cargado")

    def on_apply_fps(self) -> None:
        try:
            fps = int(str(self.fps_var.get()).strip())
            if not 30 <= fps <= 500:
                raise ValueError("FPS fuera de rango")
            data, flags = self._current_document()
            flags["DFIntTaskSchedulerTargetFps"] = fps
            flags["DFIntApplicationFrameRate"] = fps
            self.text.delete("1.0", "end")
            self.text.insert("1.0", dumps_document(data))
            self.status_var.set(f"FPS target = {fps}")
        except (ValueError, json.JSONDecodeError) as exc:
            messagebox.showerror(APP_TITLE, str(exc), parent=self.root)

    def on_open(self) -> None:
        path = filedialog.askopenfilename(
            parent=self.root,
            title="Abrir JSON de flags",
            filetypes=(("JSON", "*.json"), ("Todos", "*.*")),
        )
        if not path:
            return
        try:
            data = json.loads(Path(path).read_text(encoding="utf-8"))
            parse_document(dumps_document(data))
            self._set_document(data)
            self.status_var.set(f"abierto: {path}")
        except (OSError, ValueError, json.JSONDecodeError) as exc:
            messagebox.showerror(APP_TITLE, str(exc), parent=self.root)

    def on_save(self) -> None:
        path = filedialog.asksaveasfilename(
            parent=self.root,
            title="Guardar JSON de flags",
            defaultextension=".json",
            filetypes=(("JSON", "*.json"), ("Todos", "*.*")),
        )
        if not path:
            return
        try:
            data, _ = self._current_document()
            Path(path).write_text(dumps_document(data), encoding="utf-8")
            self.status_var.set(f"guardado: {path}")
        except (OSError, ValueError, json.JSONDecodeError) as exc:
            messagebox.showerror(APP_TITLE, str(exc), parent=self.root)

    def on_apply(self, mode: str = "both") -> None:
        if self.busy:
            return
        try:
            _, flags = self._current_document()
            pid = int(str(self.pid_var.get()).strip() or "0")
        except (ValueError, json.JSONDecodeError) as exc:
            messagebox.showerror(APP_TITLE, str(exc), parent=self.root)
            return

        opts = {
            "pid": pid,
            "mode": mode,
            "write_json": self.mode_vars["write_json"].get(),
            "live": self.mode_vars["live"].get(),
            "all_versions": self.mode_vars["all_versions"].get(),
            "merge": self.mode_vars["merge"].get(),
            "refresh": self.mode_vars["refresh"].get(),
            "force": self.mode_vars["force"].get(),
        }

        self._set_busy(True)
        self.status_var.set("trabajando...")
        worker = threading.Thread(target=self._worker, args=(flags, opts), daemon=True)
        worker.start()

    def _worker(self, flags: dict[str, Any], opts: dict[str, Any]) -> None:
        writer = QueueWriter(self.q)
        mode = opts["mode"]

        with contextlib.redirect_stdout(writer), contextlib.redirect_stderr(writer):
            try:
                if mode in ("both", "json") or (mode == "both" and opts["write_json"]):
                    if opts["write_json"] or mode == "json":
                        targets = core.write_startup_flags(
                            flags,
                            None,
                            opts["all_versions"],
                            not opts["merge"],
                            True,
                        )
                        writer.write(f"[json] OK: {len(targets)} archivo(s)\n")

                if mode in ("both", "live"):
                    if not opts["live"] and mode == "both":
                        writer.write("[live] omitido por checkbox\n")
                    else:
                        pid, exe_path, running_version = core.find_client(opts["pid"])
                        base, _ = core.module_info(pid)
                        writer.write(
                            f"[process] pid={pid} build={running_version} base=0x{base:X} exe={exe_path}\n"
                        )

                        source_version, resolved, source = core.resolve_offsets(
                            flags, running_version, opts["refresh"]
                        )
                        writer.write(f"[offsets] {source}; resueltos {len(resolved)}/{len(flags)}\n")

                        if mode == "offsets":
                            missing = [name for name in flags if name not in resolved]
                            if missing:
                                writer.write("[offsets] sin RVA: " + ", ".join(missing) + "\n")
                            self.q.put(("done", "RVAs verificadas"))
                            return

                        if source_version and running_version and source_version != running_version and not opts["force"]:
                            writer.write(
                                f"[live] omitido: dump {source_version} != build {running_version}; JSON quedo aplicado\n"
                            )
                            self.q.put(("done", "listo; live omitido por build"))
                            return
                        if not resolved:
                            writer.write("[live] omitido: ningun flag tiene RVA\n")
                            self.q.put(("done", "listo; live sin RVAs"))
                            return
                        if not base:
                            raise core.InjectError("no se pudo resolver la base de RobloxPlayerBeta")

                        core.apply_live_flags(flags, resolved, pid, base, True)

                if mode == "offsets":
                    source_version, resolved, source = core.resolve_offsets(flags, "", True)
                    writer.write(f"[offsets] {source}; resueltos {len(resolved)}/{len(flags)}\n")
                    missing = [name for name in flags if name not in resolved]
                    if missing:
                        writer.write("[offsets] sin RVA: " + ", ".join(missing) + "\n")
                    self.q.put(("done", "RVAs verificadas"))
                    return

                self.q.put(("done", "listo"))
            except Exception as exc:
                writer.flush()
                self.q.put(("log", traceback.format_exc().rstrip()))
                self.q.put(("error", f"{type(exc).__name__}: {exc}"))

    def run(self) -> int:
        self.root.mainloop()
        return 0


def main() -> int:
    app = App()
    return app.run()


if __name__ == "__main__":
    raise SystemExit(main())
