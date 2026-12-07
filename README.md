# WSL2 Keep-Alive

A lightweight Windows utility that keeps a WSL2 distribution awake (such as Ubuntu) with a 5-second ping loop, runs silently from the system tray, and keeps log output bounded.

## Features

* **5-Second Keep-Alive Loop:** Periodically runs `wsl.exe` to prevent WSL2 from going idle and shutting down, with overlap protection and timeout handling.

* **Silent Tray Interface:** Launches hidden via `start.vbs` using 64-bit PowerShell when available (`Sysnative`), displaying a custom tray icon, balloon notification, tooltip status (`Login: ON` / `Login: OFF`), **Show Log**, and **Exit**.

* **Start at Login:** Toggles a shortcut in your Startup folder (`shell:startup`), so the tray app starts automatically when you sign in. No Task Scheduler, no UAC prompt, and no stored password.

## Files

* `start.vbs` — Silent VBScript launcher that resolves `main.ps1` and starts PowerShell with `-WindowStyle Hidden`.

* `main.ps1` — Main script for the interactive tray GUI and keep-alive loop.

* `wsl-keepalive.log` — Auto-generated log file (capped at \~256 KB).

## Usage

1. Place `start.vbs` and `main.ps1` in the same folder.

2. Double-click `start.vbs` to start the tray application.

3. Right-click the tray icon to:

   * Toggle **Start at Login** (creates or removes the `WSL Keep-Alive` shortcut in your Startup folder).

   * Click **Show Log** to inspect `wsl-keepalive.log` in Notepad.

   * Click **Exit** to stop the tray timer and remove the tray icon.

## Compatibility

* Designed for **Windows 10 and Windows 11** with **WSL2** installed (`wsl.exe`).

* WSL cannot run as `NT AUTHORITY\SYSTEM` (`WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED`), so the keep-alive runs as your signed-in user. If an older `WSL-KeepAlive-Boot` scheduled task exists from a previous version, delete it once in Task Scheduler.
