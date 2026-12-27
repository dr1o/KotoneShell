"""
Local named-pipe IPC server & client (`P3R_Kotone_Shell`) via QtNetwork.
Enables single-instance detection, CLI triggers, and future YASB click hooks.
"""
from __future__ import annotations

from PySide6.QtCore import QObject, Signal
from PySide6.QtNetwork import QLocalServer, QLocalSocket

PIPE_NAME = "P3R_Kotone_Shell_IPC"


def send_ipc_command(command: str, timeout_ms: int = 400) -> bool:
    """Send a command to an already-running Kotone Shell daemon. Returns True if delivered."""
    sock = QLocalSocket()
    sock.connectToServer(PIPE_NAME)
    if not sock.waitForConnected(timeout_ms):
        return False
    sock.write((command.strip() + "\n").encode("utf-8"))
    sock.flush()
    sock.waitForBytesWritten(timeout_ms)
    sock.disconnectFromServer()
    return True


class ShellIpcServer(QObject):
    """Receives single-line commands like `toggle searchapp`, `open searchapp`, `quit`."""

    commandReceived = Signal(str)

    def __init__(self) -> None:
        super().__init__()
        self._server = QLocalServer(self)
        QLocalServer.removeServer(PIPE_NAME)
        self._server.listen(PIPE_NAME)
        self._server.newConnection.connect(self._on_connection)

    def _on_connection(self) -> None:
        while self._server.hasPendingConnections():
            sock = self._server.nextPendingConnection()
            sock.readyRead.connect(lambda s=sock: self._on_read(s))
            sock.disconnected.connect(sock.deleteLater)

    def _on_read(self, sock: QLocalSocket) -> None:
        data = bytes(sock.readAll()).decode("utf-8", errors="ignore")
        for line in data.splitlines():
            cmd = line.strip()
            if cmd:
                self.commandReceived.emit(cmd)

    def close(self) -> None:
        self._server.close()
        QLocalServer.removeServer(PIPE_NAME)
