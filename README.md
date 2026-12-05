# WSL2 Keep-Alive

A lightweight Windows utility that keeps a WSL2 distribution awake (such as Ubuntu) with a 5-second ping loop, runs silently via a system tray app or a pre-login `SYSTEM` scheduled task, and keeps log output bounded.

## Features

* **5-Second Keep-Alive Loop:** Periodically runs `wsl.exe` to prevent WSL2 from going idle and shutting down, with overlap protection and timeout handling.

* **Silent Tray Interface:** Launches hidden via `start.vbs` using 64-bit PowerShell when available (`Sysnative`), displaying a custom tray icon, balloon notification, tooltip status (`Boot: ON` / `Boot: OFF`), **Show Log**, and **Exit**.

* **Pre-Login Boot Task (`-BackgroundLoop`):** Registers `WSL-KeepAlive-Boot` under `NT AUTHORITY\SYSTEM` at startup (`ONSTART`) running `main.ps1 -BackgroundLoop` so WSL2 stays active even before signing in.

## Files

* `start.vbs` — Silent VBScript launcher that resolves `main.ps1` and starts PowerShell with `-WindowStyle Hidden`.

* `main.ps1` — Main script supporting both `-BackgroundLoop` (headless loop for Task Scheduler) and interactive tray GUI mode.

* `wsl-keepalive.log` — Auto-generated log file (capped at \~256 KB).

## Usage

1. Place `start.vbs` and `main.ps1` in the same folder.

2. Double-click `start.vbs` to start the tray application.

3. Right-click the tray icon to:

   * Toggle **Start at Boot** (approving the UAC prompt to create or remove the `WSL-KeepAlive-Boot` scheduled task).

   * Click **Show Log** to inspect `wsl-keepalive.log` in Notepad.

   * Click **Exit** to stop the tray timer and remove the tray icon.

## Compatibility

* Designed for **Windows 10 and Windows 11** with **WSL2** installed (`schtasks.exe` and `wsl.exe`).
