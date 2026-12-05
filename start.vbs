Option Explicit

Dim fso, shell, scriptDir, ps1Path, psExe, sysNativePs, cmd
Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")

scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
ps1Path = fso.BuildPath(scriptDir, "main.ps1")

If Not fso.FileExists(ps1Path) Then
    MsgBox "Cannot find main.ps1 in:" & vbCrLf & scriptDir, vbCritical, "WSL Keep-Alive"
    WScript.Quit 1
End If

psExe = "powershell.exe"
sysNativePs = shell.ExpandEnvironmentStrings("%WINDIR%") & "\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
If fso.FileExists(sysNativePs) Then
    psExe = """" & sysNativePs & """"
End If

cmd = psExe & " -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & ps1Path & """"
shell.Run cmd, 0, False