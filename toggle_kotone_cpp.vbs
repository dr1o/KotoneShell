Set WshShell = CreateObject("WScript.Shell")
Set Env = WshShell.Environment("PROCESS")
Env("PATH") = "C:\msys64\ucrt64\bin;" & Env("PATH")
WshShell.CurrentDirectory = "C:\P3R linux port"

Set objWMIService = GetObject("winmgmts:\\.\root\cimv2")
Set colProcs = objWMIService.ExecQuery("SELECT ProcessId FROM Win32_Process WHERE Name = 'KotoneShell.exe'")

If colProcs.Count > 0 Then
    ' Cleanly quit (unhooks keyboard & restores Windows Taskbar)
    WshShell.Run """C:\P3R linux port\cpp\build\KotoneShell.exe"" --cmd quit", 0, False
Else
    ' Launch KotoneShell v2 silently
    WshShell.Run """C:\P3R linux port\cpp\build\KotoneShell.exe""", 0, False
End If
