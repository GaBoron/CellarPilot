"""Run explicitly authorized REPENTOGON diagnostics on a private Windows desktop.

Requires psutil and pywin32. The desktop isolates display and input, not files.
Do not open the game or the launcher during a run. Only a verified temporary
local Dead God slot may be selected. Steam files are read for comparison only.
"""
import argparse
from copy import copy
import os
import re
import time
import uuid
import zipfile
from contextlib import ExitStack
from pathlib import Path

import psutil
import pythoncom
import pywintypes
import win32api
import win32con
import win32event
import win32file
import win32gui
import win32job
import win32process
import win32service
from win32com.shell import shell, shellcon

import native
import pilot_trace
import save_fixture

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "cellar_pilot"
GAME = Path(os.environ.get("PILOT_GAME_ROOT",
            r"C:\Program Files (x86)\Steam\steamapps\common\The Binding of Isaac Rebirth"))
LAUNCHER = Path(os.environ.get("PILOT_LAUNCHER", r"C:\apps\REPENTOGONLauncher\REPENTOGONLauncher.exe"))
SAVES = Path(shell.SHGetFolderPath(0, shellcon.CSIDL_PERSONAL, 0, 0)) / "My Games/Binding of Isaac Repentance+"
MAIN = GAME / "mods/cellar_pilot/main.lua"
OPTIONS = SAVES / "options.ini"
ENGINE_LOG = SAVES / "log.txt"
OFFLINE = SAVES / "Repentogon"
SLOT = "rgon_steam_persistentgamedata1.dat"


def require(condition, reason):
    if not condition:
        raise RuntimeError(reason)


class EngineExit(RuntimeError):
    """An unexpected game exit, eligible for a verified restart."""


def parse(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--allow-local-copy", action="store_true", required=True,
                        help="authorize temporary offline settings and the verified local test slot")
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--first", type=int, required=True, help="zero-based matrix offset")
    parser.add_argument("--count", type=int, required=True)
    parser.add_argument("--updates", type=int, required=True, help="extra engine updates per render (0..128)")
    parser.add_argument("--seconds", type=int, required=True, help="wall-clock limit including startup")
    parser.add_argument("--log", type=Path, required=True, help="new engine log outside game and save directories")
    parser.add_argument("--reference-log", type=Path,
                        help="reproduce the first recorded session for --seed instead of a matrix entry")
    parser.add_argument("--resume-on-exit", action="store_true",
                        help="retry an interrupted matrix entry after verifying restoration")
    parser.add_argument("--audit", action="store_true", help="include read-only pickup audit")
    # Accepted for older invocations. Selecting the test slot is now mandatory.
    parser.add_argument("--menu-slot1", action="store_true", help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    if not 0 <= args.first < args.first + args.count <= len(native.matrix(args.seed)):
        parser.error("invalid matrix slice")
    if args.reference_log and (args.first != 0 or args.count != 1):
        parser.error("a reference run requires --first 0 --count 1")
    if args.reference_log and args.resume_on_exit:
        parser.error("reference runs cannot resume a matrix")
    if not 0 <= args.updates <= 128 or args.seconds <= 0:
        parser.error("invalid update count or time limit")
    args.log = args.log.absolute()
    return args


def driver(args):
    reference = pilot_trace.read(args.reference_log, args.seed) if args.reference_log else None
    jobs = [] if reference else native.matrix(args.seed)[args.first:args.first + args.count]
    queue = native.queue(jobs, args.updates, reference=reference).encode()
    queue += b"\nqueue.menuSlot1=true\nqueue.localKeys=true\nqueue.requiredUnlocks={"
    queue += ",".join(map(str, save_fixture.REQUIRED)).encode() + b"}"
    audit = b"local audit=nil"
    if args.audit:
        audit = b"local audit=(function()\n" + (HERE / "pickup_audit.lua").read_bytes() + b"\nend)()"
    return b"\n".join((queue, audit, (HERE / "engine.lua").read_bytes()))


def offline_settings(raw):
    settings = dict(SteamCloud=0, PauseOnFocusLost=0, Fullscreen=0, MusicVolume="0.0000",
                    SFXVolume="0.0000", WindowWidth=640, WindowHeight=360, MaxRenderScale=1)
    for key, value in settings.items():
        raw, n = re.subn(rb"(?im)^[ \t]*" + key.encode() + rb"[ \t]*=[^\r\n]*",
                         f"{key}={value}".encode(), raw)
        require(n == 1, f"Missing or duplicate option {key}")
    return raw


def check_path(path):
    require(path.resolve() == path and path.is_absolute(), f"Unsafe path: {path}")
    require(win32file.GetDriveType(path.anchor) == win32con.DRIVE_FIXED, f"Not a fixed drive: {path}")
    if path.exists():
        require(path.is_file() and path.stat().st_nlink == 1, f"Expected a regular file: {path}")


def idle():
    names = {"isaac-ng.exe", "repentogonlauncher.exe"}
    require(not any((p.info["name"] or "").lower() in names for p in psutil.process_iter(["name"])),
            "Isaac or REPENTOGON Launcher is already running")


def check_client():
    # The Steam build may spawn the desktop client and exit with 0x35
    # if the user closed it. Never use a test run to start that client.
    require(any((p.info["name"] or "").lower() == "steam.exe" for p in psutil.process_iter(["name"])),
            "Steam client absent. Skipping the Steam build to avoid launching the client.")


def preflight(log, resuming=False):
    require(not os.environ.get("PILOT_TEST_SAVE"),
            "PILOT_TEST_SAVE is for offline Lua tests only. Engine launch disabled.")
    idle()
    check_client()
    require(LAUNCHER.name.lower() == "repentogonlauncher.exe", "Unexpected launcher")
    for path in (LAUNCHER, GAME / "isaac-ng.exe", OPTIONS, ENGINE_LOG, MAIN, save_fixture.DEFAULT):
        check_path(path)
        require(path.is_file(), f"Missing {path}")
    paths = (GAME / "Repentogon/savedatapath.txt").read_text(encoding="utf-8-sig")
    for name, expected in (("Save Data", SAVES), ("Modding Data", GAME / "mods")):
        require(any(Path(line.split(": ", 1)[1]) == expected for line in paths.splitlines()
                    if line.startswith(f"{name} Path: ")), f"Unexpected {name} directory")
    require(OFFLINE.is_dir(), "No REPENTOGON profile")
    for folder in (OFFLINE, SAVES):
        for pattern in ("*persistentgamedata*.dat", "*gamestate*.dat"):
            require(not any(folder.glob(pattern)), f"Existing local save in {folder}")
    for src in SOURCE.glob("*.lua"):
        installed = MAIN.parent / src.name
        require(installed.read_text(encoding="utf-8") == src.read_text(encoding="utf-8"),
                f"Installed mod differs from source: {src.name}")
    override = os.environ.get("PILOT_CLOUD_SAVE")
    candidates = [Path(override)] if override else list((GAME.parents[2] / "userdata").glob(f"*/250900/remote/{SLOT}"))
    require(len(candidates) == 1, "Set PILOT_CLOUD_SAVE to the correct Steam slot 1 file")
    cloud = candidates[0]
    check_path(cloud)
    require(cloud.parts[-3:] == ("250900", "remote", SLOT) and cloud.stat().st_size > 0,
            "Invalid Steam source")
    check_path(log)
    require(log.parent.is_dir() and log.exists() == resuming and ":" not in log.name,
            "Expected the current log when resuming or a new log on initial launch")
    for root in (GAME, SAVES.parent, LAUNCHER.parent, cloud.parents[3], save_fixture.DEFAULT.parent):
        require(not log.is_relative_to(root), f"Log would overlap protected directory: {root}")
    return cloud


def tracked():
    files = {MAIN, GAME / "Repentogon/repentogon.log", LAUNCHER.parent / "launcher.log",
             SAVES.parent / "repentogon_launcher.ini"}
    files.update(SAVES.glob("*"))
    for folder in (GAME / "data", OFFLINE, SAVES / "save_backups"):
        files.update(folder.rglob("*"))
    return {f for f in files if f.is_file()}


def recycle(paths):
    # Windows 8+ FOFX_RECYCLEONDELETE, absent from some pywin32 builds.
    op = pythoncom.CoCreateInstance(shell.CLSID_FileOperation, None, pythoncom.CLSCTX_INPROC_SERVER,
                                   shell.IID_IFileOperation)
    op.SetOperationFlags(0x00080000 | shellcon.FOF_ALLOWUNDO | shellcon.FOF_NO_UI | shellcon.FOFX_EARLYFAILURE)
    for path in paths:
        check_path(path)
        item = shell.SHCreateItemFromParsingName(str(path), None, shell.IID_IShellItem)
        op.DeleteItem(item, None)
    op.PerformOperations()
    require(not op.GetAnyOperationsAborted() and not any(p.exists() for p in paths),
            f"Recycle failed. Check {paths}")


def restore(before, archive):
    idle()
    errors = []
    for path, original in before.items():
        try:
            check_path(path)
            if not path.exists() or path.read_bytes() != original:
                path.write_bytes(original)
            require(path.read_bytes() == original, f"Restore mismatch: {path}")
        except (OSError, RuntimeError) as exc:
            errors.append(str(exc))
    require(not errors, f"Recovery required from {archive}: {errors}")
    disposable = []
    for path in tracked() - before.keys():
        if path == SAVES / "persistentgamedata1.dat":
            disposable.append(path)
        elif (path.is_relative_to(SAVES) or path.is_relative_to(GAME / "data")) and re.fullmatch(
                r"(?i)(?:\d{8}\.)?rgon_persistentgamedata[123]\.dat|savesyncstatus\.json|"
                r"(?:ex_)?(?:local_)?gamestate[123]\.(?:dat|json)|save[123]\.dat", path.name):
            disposable.append(path)
        else:
            print("Unrecognized new file left in place:", path, flush=True)
    recycle([*disposable, archive])


def decline_self_update(desktop, launcher_pid):
    # Only the private launcher's version prompt, never another dialog.
    # Keep the installed build for the entire benchmark.
    for hwnd in desktop.EnumDesktopWindows():
        if (win32process.GetWindowThreadProcessId(hwnd)[1] != launcher_pid
                or win32gui.GetClassName(hwnd) != "#32770"
                or win32gui.GetWindowText(hwnd) != "REPENTOGON Launcher Updater"):
            continue
        labels = []

        def collect(child, _):
            if win32gui.GetClassName(child) == "Static":
                labels.append(win32gui.GetWindowText(child))
            return True

        win32gui.EnumChildWindows(hwnd, collect, None)
        prompt = (r"An update is available for the launcher\.\s+It will update from version "
                  r"[\w.-]+ to version [\w.-]+\.\s+Do you want to update now\?")
        if any(re.fullmatch(prompt, label) for label in labels):
            button = win32gui.GetDlgItem(hwnd, win32con.IDNO)
            require(button and win32gui.GetClassName(button) == "Button", "Missing No button")
            win32gui.PostMessage(hwnd, win32con.WM_COMMAND, win32con.IDNO, button)
            print("Declined launcher self-update on private desktop.", flush=True)
            return True
    return False


def local_confirm(desktop, running):
    # Only post to a top-level window of this job on the new desktop.
    # Never focus a window or issue a system-wide keyboard event.
    windows = []
    for hwnd in desktop.EnumDesktopWindows():
        pid = win32process.GetWindowThreadProcessId(hwnd)[1]
        if pid not in running or win32gui.GetWindow(hwnd, win32con.GW_OWNER):
            continue
        if Path(psutil.Process(pid).exe()) not in (GAME / "isaac-ng.exe", GAME / "Repentogon/isaac-ng.exe"):
            continue
        left, top, right, bottom = win32gui.GetClientRect(hwnd)
        title = win32gui.GetWindowText(hwnd)
        if (right - left >= 320 and bottom - top >= 180 and win32gui.GetClassName(hwnd) != "#32770"
                and win32gui.IsWindowVisible(hwnd) and "isaac" in title.lower()):
            windows.append(hwnd)
    require(len(windows) == 1, f"Expected one game window, got {len(windows)}")
    window = windows[0]
    print("Local confirm:", win32gui.GetClassName(window), flush=True)
    win32gui.PostMessage(window, win32con.WM_KEYDOWN, win32con.VK_RETURN, 0x001c0001)
    time.sleep(0.09)
    win32gui.PostMessage(window, win32con.WM_KEYUP, win32con.VK_RETURN, -1071906815)


def monitor(job, output, seconds, previous, desktop, launcher_pid):
    deadline = time.monotonic() + seconds
    offset, tail = 0, b""
    declined = False
    keys = set()
    while time.monotonic() < deadline:
        time.sleep(0.5)
        running = win32job.QueryInformationJobObject(job, win32job.JobObjectBasicProcessIdList)
        for pid in running or ():
            try:
                require(psutil.Process(pid).name().lower() != "steam.exe",
                        "Engine attempted to launch Steam. Stopping the private job.")
            except psutil.NoSuchProcess:
                continue
        if not declined and not offset and launcher_pid in (running or ()):
            declined = decline_self_update(desktop, launcher_pid)
        if ENGINE_LOG.exists() and ENGINE_LOG.stat().st_mtime_ns != previous:
            with ENGINE_LOG.open("rb") as src:
                src.seek(offset)
                data = src.read()
                offset = src.tell()
            output.write(data)
            output.flush()
            lines = (tail + data).split(b"\n")
            tail = lines.pop()
            for line in lines:
                if line.strip().endswith((b"[PilotLab] menu key title", b"[PilotLab] menu key save")):
                    key = line.strip().split()[-1]
                    require(key not in keys, "Duplicate confirmation")
                    keys.add(key)
                    local_confirm(desktop, running)
                if any(s in line for s in (b"from Steam Cloud", b"to Steam Cloud", b"SteamCloud!")):
                    raise RuntimeError("Cloud access detected")
                if b"Different number of achievements" in line:
                    raise RuntimeError("Incompatible engine slot: " + line.decode("utf-8", "replace"))
                if re.search(rb"\[PilotLab\] (?:bootstrap|menu|profile|fixture|replay|loop|audit|begin|loadout|boss|result|abort|finish)", line):
                    print(line.decode("utf-8", "replace").strip(), flush=True)
                if b"[PilotLab] abort" in line or b"Lua Error" in line or b"Error in mod" in line:
                    raise RuntimeError(line.decode("utf-8", "replace"))
                if b"[PilotLab] finish" in line:
                    return
        if not running:
            raise EngineExit("Engine exited before completing the queue")
    raise TimeoutError("Engine time limit reached. Partial log preserved.")


def stop_job(desktop, job):
    try:
        owned = win32job.QueryInformationJobObject(job, win32job.JobObjectBasicProcessIdList)
        for hwnd in desktop.EnumDesktopWindows():
            if win32process.GetWindowThreadProcessId(hwnd)[1] in owned and win32gui.IsWindowVisible(hwnd):
                win32gui.PostMessage(hwnd, win32con.WM_CLOSE, 0, 0)
        for _ in range(30):
            if not win32job.QueryInformationJobObject(job, win32job.JobObjectBasicProcessIdList):
                return
            time.sleep(0.2)
    except pywintypes.error:
        pass
    win32job.TerminateJobObject(job, 0)
    time.sleep(1)


def run_private(output, seconds, previous):
    name = "Pilot" + uuid.uuid4().hex
    with ExitStack() as stack:
        desktop = win32service.CreateDesktop(name, 0, 0x1ff, None)
        stack.callback(desktop.CloseDesktop)
        job = win32job.CreateJobObject(None, name)
        stack.callback(job.Close)
        info = win32job.QueryInformationJobObject(job, win32job.JobObjectExtendedLimitInformation)
        info["BasicLimitInformation"]["LimitFlags"] |= win32job.JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        win32job.SetInformationJobObject(job, win32job.JobObjectExtendedLimitInformation, info)
        startup = win32process.STARTUPINFO()
        startup.lpDesktop = "winsta0\\" + name
        startup.dwFlags = win32con.STARTF_USESHOWWINDOW
        startup.wShowWindow = win32con.SW_HIDE
        command = f'"{LAUNCHER}" --isaac="{GAME}\\isaac-ng.exe"'
        proc, thread, launcher_pid, _ = win32process.CreateProcess(
            str(LAUNCHER), command, None, None, False, win32con.CREATE_SUSPENDED, None, str(LAUNCHER.parent), startup)
        stack.callback(proc.Close)
        stack.callback(thread.Close)
        try:
            win32job.AssignProcessToJobObject(job, proc)
        except BaseException:
            win32api.TerminateProcess(proc, 1)
            raise
        stack.callback(stop_job, desktop, job)
        check_client()
        win32process.ResumeThread(thread)
        monitor(job, output, seconds, previous, desktop, launcher_pid)


def run_slice(args):
    mutex = win32event.CreateMutex(None, False, "Local\\CellarPilotLab")
    require(win32api.GetLastError() != 183, "Another lab is active")
    cloud = preflight(args.log, args.resuming)
    fixture, _ = save_fixture.verified(save_fixture.DEFAULT)
    script = driver(args)
    remote = {f: f.read_bytes() for f in cloud.parent.glob("*.dat")}
    before = {}
    for path in (MAIN, OPTIONS, *tracked()):
        check_path(path)
        before[path] = path.read_bytes()
    configs = {file: offline_settings(before[file])
               for file in (OPTIONS, OFFLINE / "vanilla_options.ini") if file in before}
    archive = args.log.with_name(args.log.name + ".rollback.zip")
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED) as bundle:
        for path, data in before.items():
            bundle.writestr(path.drive[0] + "/" + path.relative_to(path.anchor).as_posix(), data)
    print("Rollback archive:", archive, flush=True)
    with args.log.open("ab" if args.resuming else "xb") as output:
        if args.resuming:
            output.write(b"\n")
        idle()
        previous = ENGINE_LOG.stat().st_mtime_ns
        try:
            for file, cfg in configs.items():
                file.write_bytes(cfg)
                require(file.read_bytes() == cfg, "Could not verify offline mode")
            # A vanilla Rep+ profile may have more achievements than the
            # installed RGON build. Let its native first-run import copy
            # shared unlocks into a correctly sized local RGON slot.
            slot = SAVES / "persistentgamedata1.dat"
            with slot.open("xb") as copy:
                copy.write(fixture)
            require(slot.read_bytes() == fixture, "Local test slot mismatch")
            MAIN.write_bytes(before[MAIN] + b"\n" + script)
            run_private(output, args.seconds, previous)
        finally:
            restore(before, archive)
            require(remote == {f: f.read_bytes() for f in cloud.parent.glob("*.dat")},
                    "Steam data changed during run. No cloud files restored or overwritten.")
            print("Recovered original files and verified unchanged Steam data.", flush=True)
            mutex.Close()


def main(args):
    end = args.first + args.count
    deadline = time.monotonic() + args.seconds
    part = copy(args)
    part.resuming = False
    retries = 0
    while part.first < end:
        try:
            return run_slice(part)
        except EngineExit:
            if not args.resume_on_exit:
                raise
        # run_slice can propagate EngineExit only after verified recovery.
        with part.log.open(encoding="utf-8", errors="replace") as stream:
            rows = native.results(stream, args.seed)
        start = native.resume_index(rows, part.first, end)
        retries = retries + 1 if start == part.first else 1
        require(retries <= 2, f"Repeated engine exit at queue offset {start}")
        part.first, part.count, part.resuming = start, end - start, True
        part.seconds = int(deadline - time.monotonic())
        require(part.seconds > 0, "Queue deadline exceeded")
        print(f"Recovered. Resuming at offset {start}, {part.count} remaining.", flush=True)


if __name__ == "__main__":
    main(parse())
