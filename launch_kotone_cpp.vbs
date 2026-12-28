Set WshShell = CreateObject("WScript.Shell")
Set Env = WshShell.Environment("PROCESS")
Env("PATH") = "C:\msys64\ucrt64\bin;" & Env("PATH")
WshShell.CurrentDirectory = "C:\P3R linux port"
WshShell.Run """C:\P3R linux port\cpp\build\KotoneShell.exe""", 0, False
