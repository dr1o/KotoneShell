#include "ActiveWindows.h"
#include "AppScanner.h"
#include "AudioDisplay.h"
#include "BatteryParty.h"
#include "CalendarNotes.h"
#include "ClipboardVault.h"
#include "FuukaBrain.h"
#include "GlobalHotkeys.h"
#include "HardwareControl.h"
#include "MediaPlayer.h"
#include "MemoryHelper.h"
#include "NetworkBackend.h"
#include "Notifications.h"
#include "OsdMonitor.h"
#include "SettingsStore.h"
#include "SfxManager.h"
#include "ShellController.h"
#include "Snipper.h"
#include "TaskManager.h"
#include "TaskbarManager.h"
#include "UniversalSearch.h"
#include "WalkmanDevice.h"
#include "WinKeyHook.h"
#include "WindowEvents.h"
#include "WindowHelper.h"

#include <QAction>
#include <QActionGroup>
#include <QApplication>
#include <QColor>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFontDatabase>
#include <QIcon>
#include <QLocalServer>
#include <QLocalSocket>
#include <QMenu>
#include <QPainter>
#include <QPixmap>
#include <QPolygon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QSurfaceFormat>
#include <QSystemTrayIcon>
#include <QTextStream>
#include <QTimer>
#include <QUrl>
#include <windows.h>

static const QString kIpcName = QStringLiteral("P3R_KotoneShell_Cpp_IPC");
static QFile *g_logFile = nullptr;

static void messageHandler(QtMsgType type, const QMessageLogContext &, const QString &msg) {
    if (!g_logFile || !g_logFile->isOpen()) return;
    const char *lvl = "INFO";
    if (type == QtWarningMsg) lvl = "WARNING";
    else if (type == QtCriticalMsg || type == QtFatalMsg) lvl = "CRITICAL";
    QTextStream ts(g_logFile);
    ts << QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd HH:mm:ss"))
       << " [" << lvl << "] " << msg << "\n";
    ts.flush();
}

static QIcon makeKotoneTrayIcon() {
    QPixmap pm(32, 32);
    pm.fill(Qt::transparent);
    QPainter p(&pm);
    p.setRenderHint(QPainter::Antialiasing, true);
    p.setPen(Qt::NoPen);
    p.setBrush(QColor(QStringLiteral("#0D0D11")));
    p.drawPolygon(QPolygon({QPoint(6, 2), QPoint(30, 2), QPoint(26, 30), QPoint(2, 30)}));
    p.setBrush(QColor(QStringLiteral("#FF4D88")));
    p.drawPolygon(QPolygon({QPoint(10, 6), QPoint(25, 6), QPoint(22, 26), QPoint(7, 26)}));
    p.end();
    return QIcon(pm);
}

static bool sendIpc(const QString &cmd) {
    QLocalSocket sock;
    sock.connectToServer(kIpcName);
    if (!sock.waitForConnected(250)) return false;
    sock.write(cmd.toUtf8());
    sock.flush();
    sock.waitForBytesWritten(250);
    sock.disconnectFromServer();
    return true;
}

int main(int argc, char *argv[]) {
    qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
    qputenv("QSG_RENDER_LOOP", "threaded");

    // Enable 4x MSAA before QApplication
    QSurfaceFormat fmt;
    fmt.setSamples(4);
    QSurfaceFormat::setDefaultFormat(fmt);

    QApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    app.setApplicationName(QStringLiteral("KotoneShell"));

    // CLI single-instance IPC passthrough (e.g. KotoneShell.exe --cmd quit)
    const QStringList args = app.arguments();
    for (int i = 1; i < args.size(); ++i) {
        if (args[i] == QLatin1String("--cmd") && i + 1 < args.size()) {
            return sendIpc(args[i + 1]) ? 0 : 1;
        }
    }
    if (sendIpc(QStringLiteral("dialogue"))) {
        return 0;
    }

    const QString root = SettingsStore::rootDir();
    QFile logFile(QDir(root).filePath(QStringLiteral("kotone_shell_cpp.log")));
    if (logFile.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text)) {
        g_logFile = &logFile;
        qInstallMessageHandler(messageHandler);
    }

    // Load bundled official ATLUS Amrys font + custom fonts
    const QDir fontDir(QDir(root).filePath(QStringLiteral("assets/fonts")));
    if (fontDir.exists()) {
        for (const QString &f : fontDir.entryList({QStringLiteral("*.otf"), QStringLiteral("*.ttf")}, QDir::Files)) {
            QFontDatabase::addApplicationFont(fontDir.filePath(f));
        }
    }

    ShellController controller;
    auto *iconProvider = new WindowsIconProvider();
    auto *wipeProvider = new WipeCaptureProvider();
    auto *snipProvider = new SnipImageProvider();
    auto *clipProvider = new ClipboardImageProvider();

    AppScanner scanner(iconProvider);
    UniversalSearch universalSearch(&scanner, iconProvider);
    AudioDisplayBackend audioDisplay;
    MediaPlayerBackend mediaPlayer;
    WalkmanDevice walkmanDevice;
    BatteryPartyBackend batteryParty(&walkmanDevice);
    ActiveWindowsBackend activeWindows(iconProvider, wipeProvider);
    CalendarNotes calendarNotes;
    NetworkBackend networkBackend;
    NotificationsBackend notificationsBackend;
    SnipBackend snipBackend(snipProvider);
    FuukaBrain fuukaBrain;
    ClipboardVaultBackend clipboardVault(clipProvider);
    TaskManagerBackend taskManager;
    SfxManager sfxManager(controller.sfxEnabled());
    WindowHelper winHelper;
    OsdMonitor osdMonitor;
    HardwareControl hardwareControl(&app);
    WindowEventWatcher winEvents;
    SoloWinKeyHook winKeyHook;
    TaskbarManager taskbarMgr;

    controller.setFullscreenGuard([&hardwareControl]() { return hardwareControl.isFullscreenGameActive(); });
    winEvents.setFullscreenGuard([&hardwareControl]() { return hardwareControl.isFullscreenGameActive(); });
    fuukaBrain.setFullscreenGuard([&hardwareControl]() { return hardwareControl.isFullscreenGameActive(); });
    fuukaBrain.setSfxManager(&sfxManager);

    QObject::connect(&winEvents, &WindowEventWatcher::windowMinimized, &activeWindows, &ActiveWindowsBackend::triggerMinimizeWipe);
    QObject::connect(&winEvents, &WindowEventWatcher::windowMaximized, &activeWindows, &ActiveWindowsBackend::triggerMaximizeWipe);
    QObject::connect(&winEvents, &WindowEventWatcher::windowUnmaximized, &activeWindows, &ActiveWindowsBackend::triggerUnmaximizeWipe);
    QObject::connect(&winEvents, &WindowEventWatcher::windowMoveEnded, &activeWindows, &ActiveWindowsBackend::triggerWindowBoundsWipe);
    QObject::connect(&winEvents, &WindowEventWatcher::windowFocusSwitched, &activeWindows, &ActiveWindowsBackend::triggerFocusSwitchWipe);
    QObject::connect(&activeWindows, &ActiveWindowsBackend::wipeRequested, &winEvents, [&winEvents]() {
        winEvents.suppressBriefly(0.75);
    });

    auto triggerSnip = [&]() {
        if (controller.snipOpen()) { controller.closeSnip(); return; }
        snipBackend.captureScreen();
        controller.openSnip();
    };

    QObject::connect(&controller, &ShellController::osdPreviewRequested, &osdMonitor, &OsdMonitor::triggerPreview);
    QObject::connect(&winKeyHook, &SoloWinKeyHook::soloWinPressed, &controller, &ShellController::toggleDialogueHub);
    QObject::connect(&winKeyHook, &SoloWinKeyHook::winTabPressed, &controller, [&]() {
        if (controller.altTabOpen()) {
            controller.closeAltTab();
            return;
        }
        activeWindows.refresh();
        const int cnt = activeWindows.windows().size();
        if (cnt > 0) controller.toggleAltTabOverview(cnt);
    });
    QObject::connect(&winKeyHook, &SoloWinKeyHook::altTabStep, &controller, [&](int delta) {
        if (!controller.altTabOpen()) activeWindows.refresh();
        const int cnt = activeWindows.windows().size();
        if (cnt > 0) controller.stepAltTab(delta, cnt);
    });
    QObject::connect(&winKeyHook, &SoloWinKeyHook::altTabCommit, &controller, &ShellController::requestAltTabCommit);
    QObject::connect(&winKeyHook, &SoloWinKeyHook::altTabCancel, &controller, &ShellController::closeAltTab);
    QObject::connect(&winKeyHook, &SoloWinKeyHook::snipRequested, &controller, triggerSnip);
    QObject::connect(&winKeyHook, &SoloWinKeyHook::volumeKeyPressed, &osdMonitor, &OsdMonitor::adjustVolume);

    QQmlApplicationEngine engine;
    engine.addImportPath(QDir(root).filePath(QStringLiteral("qml")));
    engine.addImageProvider(QStringLiteral("appicon"), iconProvider);
    engine.addImageProvider(QStringLiteral("wipecap"), wipeProvider);
    engine.addImageProvider(QStringLiteral("snip"), snipProvider);
    engine.addImageProvider(QStringLiteral("clipimg"), clipProvider);

    MemoryHelper memHelper(&engine);

    QQmlContext *ctx = engine.rootContext();
    ctx->setContextProperty(QStringLiteral("Shell"), &controller);
    ctx->setContextProperty(QStringLiteral("AppScanner"), &scanner);
    ctx->setContextProperty(QStringLiteral("UniversalSearch"), &universalSearch);
    ctx->setContextProperty(QStringLiteral("AudioBackend"), &audioDisplay);
    ctx->setContextProperty(QStringLiteral("MediaBackend"), &mediaPlayer);
    ctx->setContextProperty(QStringLiteral("WalkmanDevice"), &walkmanDevice);
    ctx->setContextProperty(QStringLiteral("BatteryParty"), &batteryParty);
    ctx->setContextProperty(QStringLiteral("ActiveWindows"), &activeWindows);
    ctx->setContextProperty(QStringLiteral("CalendarNotes"), &calendarNotes);
    ctx->setContextProperty(QStringLiteral("NetworkBackend"), &networkBackend);
    ctx->setContextProperty(QStringLiteral("Notifications"), &notificationsBackend);
    ctx->setContextProperty(QStringLiteral("SnipBackend"), &snipBackend);
    ctx->setContextProperty(QStringLiteral("FuukaBrain"), &fuukaBrain);
    ctx->setContextProperty(QStringLiteral("ClipboardVaultBackend"), &clipboardVault);
    ctx->setContextProperty(QStringLiteral("TaskManagerBackend"), &taskManager);
    ctx->setContextProperty(QStringLiteral("HardwareControl"), &hardwareControl);
    ctx->setContextProperty(QStringLiteral("Sfx"), &sfxManager);
    ctx->setContextProperty(QStringLiteral("WindowHelper"), &winHelper);
    ctx->setContextProperty(QStringLiteral("OsdMonitor"), &osdMonitor);
    ctx->setContextProperty(QStringLiteral("MemoryHelper"), &memHelper);

    const QDir dlgDir(QDir(root).filePath(QStringLiteral("assets/dialogue")));
    QVariantMap dlgOverrides;
    auto urlIfExists = [&](const QString &fname) {
        const QString p = dlgDir.filePath(fname);
        return QFileInfo::exists(p) ? QUrl::fromLocalFile(p).toString() : QString();
    };
    dlgOverrides.insert(QStringLiteral("dialogueBox"), urlIfExists(QStringLiteral("dialogue_box.png")));
    dlgOverrides.insert(QStringLiteral("choiceBox"), urlIfExists(QStringLiteral("choice_box.png")));
    dlgOverrides.insert(QStringLiteral("nameplate"), urlIfExists(QStringLiteral("nameplate.png")));
    ctx->setContextProperty(QStringLiteral("DialogueOverrides"), dlgOverrides);
    ctx->setContextProperty(QStringLiteral("AssetsBaseUrl"), QUrl::fromLocalFile(QDir(root).filePath(QStringLiteral("assets")) + QLatin1Char('/')).toString());

    const QString mainQml = QDir(root).filePath(QStringLiteral("qml/Main.qml"));
    engine.load(QUrl::fromLocalFile(mainQml));
    if (engine.rootObjects().isEmpty()) {
        qCritical() << "Failed to load" << mainQml;
        return 1;
    }

    osdMonitor.start();
    winEvents.start();
    memHelper.trimBackgroundBloat(true);

    // Gentle 60s background debloat: keeps Win11 from quietly respawning SearchHost/StartMenu/Widgets/Copilot
    // while NEVER touching PowerToys if you manually launch it mid-session!
    QTimer bloatGuardTimer;
    bloatGuardTimer.setInterval(60000);
    bloatGuardTimer.setTimerType(Qt::CoarseTimer);
    QObject::connect(&bloatGuardTimer, &QTimer::timeout, &memHelper, [&memHelper]() {
        memHelper.trimBackgroundBloat(false);
    });
    bloatGuardTimer.start();

    GlobalHotkeyManager hotkeys(&app);
    auto applyHotkeys = [&]() {
        hotkeys.clearBindings();
        const QVariantMap hk = controller.hotkeys();
        hotkeys.registerCombo(QStringLiteral("toggle_dialogue"), hk.value(QStringLiteral("dialogue"), QStringLiteral("Alt+Q")).toString());
        hotkeys.registerCombo(QStringLiteral("toggle_searchapp"), hk.value(QStringLiteral("search"), QStringLiteral("Alt+Space")).toString());
        hotkeys.registerKey(QStringLiteral("toggle_searchapp_fb"), MOD_CONTROL | MOD_ALT, VK_SPACE);
        hotkeys.registerCombo(QStringLiteral("toggle_calendar"), hk.value(QStringLiteral("calendar"), QStringLiteral("Alt+C")).toString());
        hotkeys.registerCombo(QStringLiteral("toggle_clock"), hk.value(QStringLiteral("clock"), QStringLiteral("Alt+T")).toString());
        hotkeys.registerCombo(QStringLiteral("toggle_media"), hk.value(QStringLiteral("media"), QStringLiteral("Alt+M")).toString());
        hotkeys.registerCombo(QStringLiteral("toggle_mail"), QStringLiteral("Alt+N"));
        hotkeys.registerCombo(QStringLiteral("open_snip"), QStringLiteral("Alt+S"));
        hotkeys.registerKey(QStringLiteral("open_snip_prtsc"), 0, VK_SNAPSHOT);
        hotkeys.registerCombo(QStringLiteral("toggle_taskman"), QStringLiteral("Alt+A"));
        hotkeys.registerCombo(QStringLiteral("toggle_taskman_fb"), QStringLiteral("Ctrl+Alt+X"));
        hotkeys.registerCombo(QStringLiteral("toggle_clipboard"), QStringLiteral("Alt+V"));
    };
    applyHotkeys();
    QObject::connect(&controller, &ShellController::hotkeysChanged, &app, applyHotkeys);
    QObject::connect(&hotkeys, &GlobalHotkeyManager::triggered, &app, [&](const QString &name) {
        if (name == QLatin1String("toggle_dialogue")) controller.toggleDialogueHub();
        else if (name == QLatin1String("toggle_searchapp") || name == QLatin1String("toggle_searchapp_fb")) controller.toggleSearchApp();
        else if (name == QLatin1String("toggle_calendar")) controller.toggleCalendar();
        else if (name == QLatin1String("toggle_clock")) controller.toggleClockPeek();
        else if (name == QLatin1String("toggle_media")) controller.toggleMediaPeek();
        else if (name == QLatin1String("toggle_mail")) controller.toggleMailOverlay();
        else if (name == QLatin1String("open_snip") || name == QLatin1String("open_snip_prtsc")) triggerSnip();
        else if (name == QLatin1String("toggle_taskman") || name == QLatin1String("toggle_taskman_fb")) controller.toggleTaskManager();
        else if (name == QLatin1String("toggle_clipboard")) controller.toggleClipboard();
    });

    // Local IPC Server
    QLocalServer::removeServer(kIpcName);
    QLocalServer ipcServer;
    ipcServer.listen(kIpcName);
    QObject::connect(&ipcServer, &QLocalServer::newConnection, &app, [&]() {
        while (QLocalSocket *c = ipcServer.nextPendingConnection()) {
            QObject::connect(c, &QLocalSocket::readyRead, &app, [c, &controller]() {
                const QString cmd = QString::fromUtf8(c->readAll()).trimmed();
                if (!cmd.isEmpty()) controller.handleCommand(cmd);
                c->deleteLater();
            });
        }
    });

    // System Tray Icon & Menu
    QSystemTrayIcon tray(makeKotoneTrayIcon(), &app);
    tray.setToolTip(QStringLiteral("KotoneShell v2 (C++20) — Alt+Q: Hub | Alt+Space: Search | Alt+A: Analysis"));
    QMenu menu;
    menu.addAction(QStringLiteral("Kotone Dialogue Hub (Alt+Q)"), &controller, &ShellController::toggleDialogueHub);
    menu.addAction(QStringLiteral("Universal Search (Alt+Space)"), &controller, &ShellController::toggleSearchApp);
    menu.addAction(QStringLiteral("Fuuka System Analysis (Alt+A)"), &controller, &ShellController::toggleTaskManager);
    menu.addAction(QStringLiteral("Clipboard & Memos (Alt+V)"), &controller, &ShellController::toggleClipboard);
    menu.addAction(QStringLiteral("P3R Kotone Snip (Alt+S)"), &app, triggerSnip);
    menu.addSeparator();
    QAction *actTaskbar = menu.addAction(QStringLiteral("Hide Windows Taskbar"));
    actTaskbar->setCheckable(true);
    actTaskbar->setChecked(controller.hideTaskbarEnabled());
    QObject::connect(actTaskbar, &QAction::triggered, &controller, &ShellController::setHideTaskbarEnabled);
    menu.addSeparator();
    menu.addAction(QStringLiteral("Quit KotoneShell"), &controller, &ShellController::requestQuit);
    tray.setContextMenu(&menu);
    QObject::connect(&tray, &QSystemTrayIcon::activated, &app, [&](QSystemTrayIcon::ActivationReason r) {
        if (r == QSystemTrayIcon::Trigger) controller.toggleDialogueHub();
    });
    tray.show();

    auto syncHooks = [&]() { winKeyHook.configure(controller.winKeyHookEnabled(), controller.customAltTabEnabled()); };
    auto syncSfx = [&]() { sfxManager.setEnabled(controller.sfxEnabled()); };
    auto syncTaskbar = [&]() {
        actTaskbar->setChecked(controller.hideTaskbarEnabled());
        taskbarMgr.setHidden(controller.hideTaskbarEnabled());
    };
    QObject::connect(&controller, &ShellController::winKeyHookChanged, &app, syncHooks);
    QObject::connect(&controller, &ShellController::customAltTabChanged, &app, syncHooks);
    QObject::connect(&controller, &ShellController::sfxEnabledChanged, &app, syncSfx);
    QObject::connect(&controller, &ShellController::hideTaskbarChanged, &app, syncTaskbar);
    syncHooks();
    syncSfx();
    syncTaskbar();

    // Fuuka Callouts wiring
    auto safeCallout = [&](const QString &t, const QString &m, const QString &lvl) {
        if (lvl != QLatin1String("critical") && hardwareControl.isFullscreenGameActive()) return;
        controller.triggerFuukaCallout(t, m, lvl);
    };
    QObject::connect(&hardwareControl, &HardwareControl::powerEventNotice, &app, safeCallout);
    QObject::connect(&snipBackend, &SnipBackend::snipSaved, &app, [&](const QString &) {
        safeCallout(QStringLiteral("FUUKA · CAPTURE"), QStringLiteral("Got it! Screenshot copied to clipboard and saved!"), QStringLiteral("normal"));
    });

    QObject::connect(&controller, &ShellController::quitRequested, &app, [&]() {
        qInfo() << "Shutting down KotoneShell v2 (C++20)";
        sfxManager.play(QStringLiteral("hub_close"));
        taskbarMgr.restore();
        fuukaBrain.stopServer();
        hardwareControl.stop();
        winKeyHook.stop();
        winEvents.stop();
        osdMonitor.stop();
        tray.hide();
        hotkeys.unregisterAll();
        ipcServer.close();
        QTimer::singleShot(240, &app, &QApplication::quit);
    });

    // P3R Boot Cut-In: fires AFTER QML engine, hooks, taskbar, and tray are 100% loaded
    QTimer::singleShot(600, &app, [&]() {
        if (!hardwareControl.isFullscreenGameActive()) {
            activeWindows.triggerMaximizeWipe(0);
            sfxManager.play(QStringLiteral("confirm_special"));
            controller.triggerFuukaCallout(
                QStringLiteral("FUUKA · ONLINE"),
                QStringLiteral("KotoneShell v2 is active! Press Alt+Q or Win anytime."),
                QStringLiteral("normal"));
        }
    });

    QTimer::singleShot(2200, &memHelper, &MemoryHelper::reclaimIdleMemory);
    qInfo() << "KotoneShell v2 (C++20 + Qt 6) started cleanly (PID=" << GetCurrentProcessId() << ")";
    return app.exec();
}
