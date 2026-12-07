$ScriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $ScriptDir) { $ScriptDir = (Get-Location).Path }

$LogPath = Join-Path $ScriptDir "wsl-keepalive.log"
# Startup-folder shortcut used for "Start at Login" (no Task Scheduler, no elevation).
$StartupShortcutPath = Join-Path ([Environment]::GetFolderPath("Startup")) "WSL Keep-Alive.lnk"

$MaxLogBytes = 262144   # 256 KB cap
$KeepLogLines = 500     # Keep most recent 500 lines after trimming

function Trim-KeepAliveLog {
    if (-not (Test-Path -LiteralPath $LogPath)) { return }
    $fileInfo = Get-Item -LiteralPath $LogPath -ErrorAction SilentlyContinue
    if (-not $fileInfo -or $fileInfo.Length -le $MaxLogBytes) { return }

    $lines = Get-Content -LiteralPath $LogPath -Encoding UTF8 -ErrorAction SilentlyContinue
    if ($lines.Count -gt $KeepLogLines) {
        $trimmed = $lines | Select-Object -Last $KeepLogLines
        Set-Content -LiteralPath $LogPath -Value $trimmed -Encoding UTF8
    }
}

function Write-KeepAliveLog {
    param([string]$Message)
    try {
        $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        Add-Content -LiteralPath $LogPath -Value "[$ts] $Message" -Encoding UTF8
        Trim-KeepAliveLog
    } catch {
        # Ignore transient file lock errors during log writes
    }
}

function Write-CrashReport {
    param([string]$Detail)
    $crashFile = Join-Path $ScriptDir "start-error.log"
    try {
        $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        Add-Content -LiteralPath $crashFile -Value "[$ts] $Detail" -Encoding UTF8
    } catch {}
    Write-KeepAliveLog "CRASH: $Detail"
}

# Auto-detect the first Ubuntu distro name from wsl -l -q
function Get-UbuntuDistro {
    try {
        $raw = wsl.exe -l -q 2>$null | Out-String
        $lines = ($raw -replace "`0", "") -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" }
        $ubuntu = $lines | Where-Object { $_ -match "^Ubuntu" } | Select-Object -First 1
        if ($ubuntu) { return $ubuntu }
        return ($lines | Select-Object -First 1)
    } catch {
        return "Ubuntu"
    }
}

$Distro = Get-UbuntuDistro
if (-not $Distro) { $Distro = "Ubuntu" }

# Unconditionally wake/ping WSL silently (resets idle timer if running, starts if stopped)
function Invoke-WslPing {
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "wsl.exe"
        $psi.Arguments = if ($Distro) { "-d $Distro -e true" } else { "-e true" }
        $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
        $psi.CreateNoWindow = $true
        $psi.UseShellExecute = $false
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardOutput = $true
        # wsl.exe emits UTF-16LE; decode it so log entries aren't spaced out
        $psi.StandardErrorEncoding = [System.Text.Encoding]::Unicode
        $psi.StandardOutputEncoding = [System.Text.Encoding]::Unicode

        $proc = [System.Diagnostics.Process]::Start($psi)
        if ($proc) {
            $finished = $proc.WaitForExit(5000)
            if (-not $finished) {
                Write-KeepAliveLog "Ping timed out for WSL ($Distro)."
                $proc.Dispose()
                return
            }
            $code = $proc.ExitCode
            $errText = ($proc.StandardError.ReadToEnd()).Trim()
            $outText = ($proc.StandardOutput.ReadToEnd()).Trim()
            $proc.Dispose()

            if ($code -eq 0) {
                Write-KeepAliveLog "Pinged WSL ($Distro) [OK]."
            } else {
                $detail = if ($errText) { $errText } elseif ($outText) { $outText } else { "no output" }
                Write-KeepAliveLog "Ping failed for WSL ($Distro) [ExitCode=$code]: $detail"
            }
        }
    } catch {
        Write-KeepAliveLog "Ping exception for WSL ($Distro): $($_.Exception.Message)"
    }
}

# --- Tray GUI Mode ---
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function New-WslTrayIcon {
    $bmp = New-Object System.Drawing.Bitmap 16, 16
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)

    $bgBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 16, 124, 130))
    $g.FillRectangle($bgBrush, 0, 0, 16, 16)

    $font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
    $textBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
    $g.DrawString("W", $font, $textBrush, 1.5, 0.5)

    $hIcon = $bmp.GetHicon()
    $icon = [System.Drawing.Icon]::FromHandle($hIcon)

    $font.Dispose()
    $textBrush.Dispose()
    $bgBrush.Dispose()
    $g.Dispose()
    $bmp.Dispose()
    return $icon
}

# --- Start at Login (Startup folder shortcut; no Task Scheduler, no elevation) ---
function Test-StartupShortcutEnabled {
    return (Test-Path -LiteralPath $StartupShortcutPath)
}

function Update-TrayTooltip {
    param([bool]$StartupEnabled)
    $startupText = if ($StartupEnabled) { "Login: ON" } else { "Login: OFF" }
    $tip = "WSL ($Distro) | 5s | $startupText"
    if ($tip.Length -gt 63) {
        $tip = $tip.Substring(0, 63)
    }
    $notifyIcon.Text = $tip
}

function Sync-StartupUI {
    param([string]$Reason = "")
    $exists = [bool](Test-StartupShortcutEnabled)
    $startupItem.Checked = $exists
    Update-TrayTooltip -StartupEnabled $exists
    if ($Reason) {
        Write-KeepAliveLog "Synced UI ($Reason): StartAtLogin=$exists"
    }
    return $exists
}

function Set-StartupEnabled {
    param([bool]$Enable)
    $ok = $true

    try {
        if ($Enable) {
            $launcherPath = Join-Path $ScriptDir "start.vbs"
            if (-not (Test-Path -LiteralPath $launcherPath)) {
                throw "Launcher not found: $launcherPath"
            }
            $wshShell = New-Object -ComObject WScript.Shell
            $shortcut = $wshShell.CreateShortcut($StartupShortcutPath)
            $shortcut.TargetPath = Join-Path $env:WINDIR "System32\wscript.exe"
            $shortcut.Arguments = "`"$launcherPath`""
            $shortcut.WorkingDirectory = $ScriptDir
            $shortcut.Description = "WSL Keep-Alive"
            $shortcut.Save()
            Write-KeepAliveLog "Start at Login enabled (shortcut: $StartupShortcutPath)."
        } else {
            if (Test-Path -LiteralPath $StartupShortcutPath) {
                Remove-Item -LiteralPath $StartupShortcutPath -Force
            }
            Write-KeepAliveLog "Start at Login disabled."
        }
    } catch {
        $ok = $false
        Write-KeepAliveLog "Start at Login update failed: $($_.Exception.Message)"
        [System.Windows.Forms.MessageBox]::Show(
            "Could not update the Startup shortcut. Check Show Log for details.",
            "WSL Keep-Alive",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        ) | Out-Null
    }

    return (Sync-StartupUI -Reason $(if ($ok) { "after update" } else { "after failed update" }))
}

try {
    # Build Tray Icon
    $trayIcon = New-WslTrayIcon
    $notifyIcon = New-Object System.Windows.Forms.NotifyIcon
    $notifyIcon.Icon = $trayIcon
    $notifyIcon.Visible = $true

    # Build Right-Click Context Menu
    $menu = New-Object System.Windows.Forms.ContextMenuStrip

    $statusItem = $menu.Items.Add("Keep-Alive: Active (5s ping)")
    $statusItem.Enabled = $false

    $startupItem = $menu.Items.Add("Start at Login")
    $startupItem.CheckOnClick = $false
    $startupItem.Add_Click({
        $nextState = -not $startupItem.Checked
        [void](Set-StartupEnabled -Enable $nextState)
    })

    $showLogItem = $menu.Items.Add("Show Log")
    $showLogItem.Add_Click({
        if (-not (Test-Path -LiteralPath $LogPath)) {
            Write-KeepAliveLog "Log initialized."
        }
        Start-Process notepad.exe -ArgumentList "`"$LogPath`""
    })

    $menu.Items.Add("-") | Out-Null

    $exitItem = $menu.Items.Add("Exit")
    $exitItem.Add_Click({
        $timer.Stop()
        Write-KeepAliveLog "Keep-alive exited."
        $notifyIcon.Visible = $false
        $notifyIcon.Dispose()
        $trayIcon.Dispose()
        [System.Windows.Forms.Application]::Exit()
    })

    $notifyIcon.ContextMenuStrip = $menu

    # Sync initial state and refresh whenever menu opens
    [void](Sync-StartupUI -Reason "startup")
    $menu.Add_Opening({
        [void](Sync-StartupUI -Reason "menu-open")
    })

    # Show balloon tip once tray icon is ready
    $notifyIcon.BalloonTipTitle = "WSL Keep-Alive"
    $notifyIcon.BalloonTipText = "Active for '$Distro' (5s ping). Right-click the W icon for options."
    $notifyIcon.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
    $notifyIcon.ShowBalloonTip(4000)

    # Unconditional timer every 5 seconds
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 5000
    $timer.Add_Tick({
        Invoke-WslPing
    })

    Write-KeepAliveLog "Started tray keep-alive for distro '$Distro'."
    Invoke-WslPing
    $timer.Start()

    [System.Windows.Forms.Application]::Run()
} catch {
    $errInfo = "$($_.Exception.Message) (Line $($_.InvocationInfo.ScriptLineNumber))"
    Write-CrashReport $errInfo
    [System.Windows.Forms.MessageBox]::Show(
        $errInfo,
        "WSL Keep-Alive Crash",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
}
