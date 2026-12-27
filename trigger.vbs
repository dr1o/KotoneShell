Dim args, i, cmd
args = ""
For i = 0 To WScript.Arguments.Count - 1
    If i > 0 Then args = args & " "
    args = args & WScript.Arguments(i)
Next
If args = "" Then args = "toggle searchapp"
Set WshShell = CreateObject("WScript.Shell")
cmd = """C:\P3R linux port\.venv\Scripts\pythonw.exe"" ""C:\P3R linux port\cli.py"" " & args
WshShell.Run cmd, 0, False
