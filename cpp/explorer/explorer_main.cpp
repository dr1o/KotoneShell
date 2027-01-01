#include "BatchRenamer.h"
#include "ExplorerController.h"
#include "FastDirModel.h"
#include "FastSearchEngine.h"
#include "FileOpsQueue.h"
#include "FramelessWindowHelper.h"
#include "KotoneLoopPlayer.h"
#include "PreviewInspector.h"
#include "ShellThumbProvider.h"
#include "WinShellBridge.h"
#include "../src/SettingsStore.h"
#include "../src/SfxManager.h"

#include <QApplication>
#include <QColor>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFontDatabase>
#include <QIcon>
#include <QPainter>
#include <QPixmap>
#include <QPolygon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QSurfaceFormat>
#include <QTextStream>
#include <QUrl>
#include <windows.h>

static QFile *g_explorerLog = nullptr;

static void explorerMessageHandler(QtMsgType type, const QMessageLogContext &, const QString &msg) {
    if (!g_explorerLog || !g_explorerLog->isOpen()) return;
    const char *lvl = "INFO";
    if (type == QtWarningMsg) lvl = "WARNING";
    else if (type == QtCriticalMsg || type == QtFatalMsg) lvl = "CRITICAL";
    QTextStream ts(g_explorerLog);
    ts << QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd HH:mm:ss"))
       << " [" << lvl << "] " << msg << "\n";
    ts.flush();
}

static QIcon makeExplorerIcon() {
    QPixmap pm(48, 48);
    pm.fill(Qt::transparent);
    QPainter p(&pm);
    p.setRenderHint(QPainter::Antialiasing, true);
    p.setPen(Qt::NoPen);
    // Deep plum skewed back plate
    p.setBrush(QColor(QStringLiteral("#18040E")));
    p.drawPolygon(QPolygon({QPoint(8, 6), QPoint(44, 6), QPoint(40, 42), QPoint(4, 42)}));
    // Kotone pink skewed folder face
    p.setBrush(QColor(QStringLiteral("#FF4D88")));
    p.drawPolygon(QPolygon({QPoint(12, 11), QPoint(24, 11), QPoint(27, 16), QPoint(40, 16), QPoint(36, 38), QPoint(9, 38)}));
    // Electric cyan accent stripe
    p.setBrush(QColor(QStringLiteral("#00F0FF")));
    p.drawPolygon(QPolygon({QPoint(13, 19), QPoint(38, 19), QPoint(37, 22), QPoint(12, 22)}));
    p.end();
    return QIcon(pm);
}

int main(int argc, char *argv[]) {
    qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
    qputenv("QSG_RENDER_LOOP", "threaded");

    QSurfaceFormat fmt;
    fmt.setSamples(4);
    QSurfaceFormat::setDefaultFormat(fmt);

    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("KotoneExplorer"));
    app.setWindowIcon(makeExplorerIcon());

    const QString root = SettingsStore::rootDir();
    QFile logFile(QDir(root).filePath(QStringLiteral("kotone_explorer.log")));
    if (logFile.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        g_explorerLog = &logFile;
        qInstallMessageHandler(explorerMessageHandler);
    }

    // Load bundled ATLUS Amrys + custom fonts
    const QDir fontDir(QDir(root).filePath(QStringLiteral("assets/fonts")));
    if (fontDir.exists()) {
        for (const QString &f : fontDir.entryList({QStringLiteral("*.otf"), QStringLiteral("*.ttf")}, QDir::Files)) {
            QFontDatabase::addApplicationFont(fontDir.filePath(f));
        }
    }

    qmlRegisterType<KotoneLoopPlayer>("KotoneExplorer", 1, 0, "KotoneLoopPlayer");
    qmlRegisterType<FastDirModel>("KotoneExplorer", 1, 0, "FastDirModel");

    const ShellSettings initialSettings = SettingsStore::load();
    SfxManager sfx(initialSettings.sfxEnabled);
    ExplorerController controller(&sfx);
    FramelessWindowHelper frameless;
    PreviewInspector preview;
    FileOpsQueue fileOps;
    FastSearchEngine deepSearch;
    WinShellBridge winShell;
    BatchRenamer batchRenamer;

    QString initialPath;
    const QStringList args = app.arguments();
    if (args.size() >= 2) {
        const QString candidate = controller.resolvePathInput(args[1]);
        if (!candidate.isEmpty() && controller.pathExists(candidate)) {
            initialPath = candidate;
        }
    }

    QQmlApplicationEngine engine;
    engine.addImportPath(QDir(root).filePath(QStringLiteral("qml")));
    engine.addImageProvider(QStringLiteral("thumb"), new ShellThumbProvider(3));
    engine.rootContext()->setContextProperty(QStringLiteral("Explorer"), &controller);
    engine.rootContext()->setContextProperty(QStringLiteral("Sfx"), &sfx);
    engine.rootContext()->setContextProperty(QStringLiteral("Frameless"), &frameless);
    engine.rootContext()->setContextProperty(QStringLiteral("Preview"), &preview);
    engine.rootContext()->setContextProperty(QStringLiteral("FileOps"), &fileOps);
    engine.rootContext()->setContextProperty(QStringLiteral("DeepSearch"), &deepSearch);
    engine.rootContext()->setContextProperty(QStringLiteral("WinShell"), &winShell);
    engine.rootContext()->setContextProperty(QStringLiteral("BatchRenamer"), &batchRenamer);
    engine.rootContext()->setContextProperty(QStringLiteral("InitialPath"), initialPath);

    const QUrl mainUrl = QUrl::fromLocalFile(QDir(root).filePath(QStringLiteral("qml/explorer/ExplorerMain.qml")));
    engine.load(mainUrl);
    if (engine.rootObjects().isEmpty()) {
        qCritical() << "KotoneExplorer failed to load" << mainUrl;
        return 1;
    }

    qInfo() << "KotoneExplorer launched (root=" << root << ", initialPath=" << initialPath << ")";
    return app.exec();
}
