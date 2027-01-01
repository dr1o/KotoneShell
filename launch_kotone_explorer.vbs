Set WshShell = CreateObject("WScript.Shell")
Set Env = WshShell.Environment("PROCESS")
Env("PATH") = "C:\msys64\ucrt64\bin;" & Env("PATH")
WshShell.CurrentDirectory = "C:\P3R linux port"

Dim cmd
cmd = """C:\P3R linux port\cpp\build\KotoneExplorer.exe"""
If WScript.Arguments.Count > 0 Then
    cmd = cmd & " """ & WScript.Arguments(0) & """"
End If
WshShell.Run cmd, 1, False
