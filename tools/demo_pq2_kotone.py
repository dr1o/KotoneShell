"""Standalone 3D Chibi PQ2 Kotone QtQuick3D demo launcher."""
from pathlib import Path
import sys
from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication, QSurfaceFormat
from PySide6.QtQml import QQmlApplicationEngine

fmt = QSurfaceFormat()
fmt.setSamples(4)
QSurfaceFormat.setDefaultFormat(fmt)

app = QGuiApplication(sys.argv)
engine = QQmlApplicationEngine()
qml_path = Path(__file__).resolve().parent / "demo_pq2_kotone.qml"
engine.load(QUrl.fromLocalFile(str(qml_path)))
if not engine.rootObjects():
    sys.exit(1)
sys.exit(app.exec())
