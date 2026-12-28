#include "ActiveWindows.h"
#include "AppScanner.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QProcess>
#include <QScreen>
#include <QSet>
#include <windows.h>
#include <dwmapi.h>
#include <tlhelp32.h>
#include <shellapi.h>

WipeCaptureProvider::WipeCaptureProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}

QImage WipeCaptureProvider::requestImage(const QString &, QSize *size, const QSize &) {
    QImage fb(1, 1, QImage::Format_ARGB32);
    fb.fill(0);
    if (size) *size = fb.size();
    return fb;
}

ActiveWindowsBackend::ActiveWindowsBackend(WindowsIconProvider *icons, WipeCaptureProvider *wipe, QObject *parent)
    : QObject(parent), m_icons(icons), m_wipe(wipe), m_myPid(GetCurrentProcessId()) {}

static QString queryExePath(DWORD pid) {
    QString out;
    if (HANDLE hp = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid)) {
        wchar_t buf[MAX_PATH]{};
        DWORD sz = MAX_PATH;
        if (QueryFullProcessImageNameW(hp, 0, buf, &sz)) {
            out = QString::fromWCharArray(buf, static_cast<int>(sz));
        }
        CloseHandle(hp);
    }
    return out;
}

void ActiveWindowsBackend::refresh() {
    struct Ctx {
        QVariantList list;
        WindowsIconProvider *icons;
        DWORD myPid;
    } ctx{{}, m_icons, m_myPid};

    EnumWindows([](HWND hwnd, LPARAM lp) -> BOOL {
        auto *c = reinterpret_cast<Ctx *>(lp);
        if (!IsWindowVisible(hwnd)) return TRUE;
        if (GetWindow(hwnd, GW_OWNER) != nullptr) return TRUE;
        const LONG_PTR ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
        if (ex & WS_EX_TOOLWINDOW) return TRUE;

        BOOL cloaked = FALSE;
        if (SUCCEEDED(DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, &cloaked, sizeof(cloaked))) && cloaked) return TRUE;

        const int len = GetWindowTextLengthW(hwnd);
        if (len <= 0) return TRUE;

        DWORD pid = 0;
        GetWindowThreadProcessId(hwnd, &pid);
        if (pid == c->myPid) return TRUE;

        std::wstring titleBuf(len + 1, L'\0');
        GetWindowTextW(hwnd, titleBuf.data(), len + 1);
        const QString title = QString::fromWCharArray(titleBuf.c_str()).trimmed();
        if (title.isEmpty() || title == QLatin1String("Program Manager")) return TRUE;

        const QString exe = queryExePath(pid);
        const QString appName = exe.isEmpty() ? title : QFileInfo(exe).completeBaseName();
        const QString iconId = QStringLiteral("win_") + QString::fromLatin1(
            QCryptographicHash::hash((exe.isEmpty() ? title : exe).toLower().toUtf8(), QCryptographicHash::Md5).toHex().left(10));
        if (c->icons && !exe.isEmpty()) c->icons->registerPath(iconId, exe);

        c->list.push_back(QVariantMap{
            {QStringLiteral("hwnd"), reinterpret_cast<qint64>(hwnd)},
            {QStringLiteral("pid"), static_cast<qint64>(pid)},
            {QStringLiteral("title"), title},
            {QStringLiteral("appName"), appName},
            {QStringLiteral("exePath"), exe},
            {QStringLiteral("iconId"), iconId},
            {QStringLiteral("icon"), exe.isEmpty() ? QString() : (QStringLiteral("image://appicon/") + iconId)},
            {QStringLiteral("hasIcon"), exe.isEmpty() ? QString() : QStringLiteral("1")},
            {QStringLiteral("maximized"), IsZoomed(hwnd) != 0},
        });
        return TRUE;
    }, reinterpret_cast<LPARAM>(&ctx));

    m_windows = ctx.list;
    emit windowsChanged();
}

void ActiveWindowsBackend::refreshTrayApps() {
    QVariantList out;
    QSet<QString> seen;
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap != INVALID_HANDLE_VALUE) {
        PROCESSENTRY32W pe{};
        pe.dwSize = sizeof(pe);
        if (Process32FirstW(snap, &pe)) {
            do {
                const DWORD pid = pe.th32ProcessID;
                if (pid <= 4 || pid == m_myPid) continue;
                const QString exe = queryExePath(pid);
                if (exe.isEmpty()) continue;
                const QString lowExe = exe.toLower();
                if (lowExe.contains(QLatin1String("\\windows\\system32\\")) || lowExe.contains(QLatin1String("\\windows\\syswow64\\"))) continue;
                const QString name = QFileInfo(exe).completeBaseName();
                if (seen.contains(name.toLower())) continue;
                seen.insert(name.toLower());
                const QString iconId = QStringLiteral("tray_") + QString::fromLatin1(
                    QCryptographicHash::hash(lowExe.toUtf8(), QCryptographicHash::Md5).toHex().left(10));
                if (m_icons) m_icons->registerPath(iconId, exe);
                out.push_back(QVariantMap{
                    {QStringLiteral("hwnd"), static_cast<qint64>(0)},
                    {QStringLiteral("pid"), static_cast<qint64>(pid)},
                    {QStringLiteral("title"), name},
                    {QStringLiteral("appName"), QFileInfo(exe).fileName()},
                    {QStringLiteral("exePath"), exe},
                    {QStringLiteral("iconId"), iconId},
                    {QStringLiteral("icon"), QStringLiteral("image://appicon/") + iconId},
                    {QStringLiteral("hasIcon"), QStringLiteral("1")},
                    {QStringLiteral("maximized"), false},
                });
                if (out.size() >= 24) break;
            } while (Process32NextW(snap, &pe));
        }
        CloseHandle(snap);
    }
    m_trayApps = out;
    emit trayAppsChanged();
}

void ActiveWindowsBackend::focusWindow(qint64 hwndVal) {
    auto hwnd = reinterpret_cast<HWND>(hwndVal);
    if (!hwnd || !IsWindow(hwnd)) return;
    if (IsIconic(hwnd)) ShowWindow(hwnd, SW_RESTORE);
    AllowSetForegroundWindow(ASFW_ANY);
    BringWindowToTop(hwnd);
    SetForegroundWindow(hwnd);
}

void ActiveWindowsBackend::switchWithWipe(qint64 hwndVal) {
    focusWindow(hwndVal);
    const QRect g = QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->geometry() : QRect(0, 0, 1920, 1080);
    emit wipeRequested(hwndVal, g.x(), g.y(), g.width(), g.height(), false, ++m_seq, false, 0);
}

void ActiveWindowsBackend::closeWindow(qint64 hwndVal) {
    if (auto hwnd = reinterpret_cast<HWND>(hwndVal); hwnd && IsWindow(hwnd)) {
        PostMessageW(hwnd, WM_CLOSE, 0, 0);
    }
}

void ActiveWindowsBackend::minimizeWindow(qint64 hwndVal) {
    if (auto hwnd = reinterpret_cast<HWND>(hwndVal); hwnd && IsWindow(hwnd)) {
        ShowWindow(hwnd, SW_MINIMIZE);
    }
}

void ActiveWindowsBackend::toggleMaximizeWindow(qint64 hwndVal) {
    if (auto hwnd = reinterpret_cast<HWND>(hwndVal); hwnd && IsWindow(hwnd)) {
        ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
    }
}

void ActiveWindowsBackend::endTask(qint64 pid) {
    if (pid <= 4 || static_cast<DWORD>(pid) == m_myPid) return;
    if (HANDLE hp = OpenProcess(PROCESS_TERMINATE, FALSE, static_cast<DWORD>(pid))) {
        TerminateProcess(hp, 1);
        CloseHandle(hp);
    }
    refresh();
}

void ActiveWindowsBackend::launchNewInstance(const QString &exePath) {
    if (exePath.isEmpty() || !QFileInfo::exists(exePath)) return;
    ShellExecuteW(nullptr, L"open", QDir::toNativeSeparators(exePath).toStdWString().c_str(), nullptr, nullptr, SW_SHOWNORMAL);
}

void ActiveWindowsBackend::openFileLocation(const QString &exePath) {
    if (exePath.isEmpty() || !QFileInfo::exists(exePath)) return;
    QProcess::startDetached(QStringLiteral("explorer.exe"), {QStringLiteral("/select,%1").arg(exePath)});
}

void ActiveWindowsBackend::openHiddenTrayIcons() {
    keybd_event(VK_LWIN, 0, 0, 0);
    keybd_event('B', 0, 0, 0);
    keybd_event('B', 0, KEYEVENTF_KEYUP, 0);
    keybd_event(VK_LWIN, 0, KEYEVENTF_KEYUP, 0);
}

void ActiveWindowsBackend::triggerMinimizeWipe(qint64 hwnd) {
    const QRect g = QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->geometry() : QRect(0, 0, 1920, 1080);
    emit wipeRequested(hwnd, g.x(), g.y(), g.width(), g.height(), false, ++m_seq, false, 0);
}

void ActiveWindowsBackend::triggerMaximizeWipe(qint64 hwnd) {
    const QRect g = QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->geometry() : QRect(0, 0, 1920, 1080);
    emit wipeRequested(hwnd, g.x(), g.y(), g.width(), g.height(), false, ++m_seq, false, 0);
}

void ActiveWindowsBackend::triggerUnmaximizeWipe(qint64 hwnd) {
    const QRect g = QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->geometry() : QRect(0, 0, 1920, 1080);
    emit wipeRequested(hwnd, g.x(), g.y(), g.width(), g.height(), false, ++m_seq, true, hwnd);
}

void ActiveWindowsBackend::triggerWindowBoundsWipe(qint64 hwndVal) {
    auto hwnd = reinterpret_cast<HWND>(hwndVal);
    if (!hwnd || !IsWindow(hwnd)) return;
    RECT r{};
    if (!GetWindowRect(hwnd, &r)) return;
    const qreal dpr = QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->devicePixelRatio() : 1.0;
    emit wipeRequested(hwndVal, int(r.left / dpr), int(r.top / dpr), int((r.right - r.left) / dpr), int((r.bottom - r.top) / dpr), false, ++m_seq, false, 0);
}

void ActiveWindowsBackend::triggerFocusSwitchWipe(qint64 prevHwnd, qint64 nextHwnd) {
    auto ph = reinterpret_cast<HWND>(prevHwnd);
    if (!ph || !IsWindow(ph)) {
        triggerWindowBoundsWipe(nextHwnd);
        return;
    }
    RECT r{};
    if (!GetWindowRect(ph, &r)) return;
    const qreal dpr = QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->devicePixelRatio() : 1.0;
    emit wipeRequested(prevHwnd, int(r.left / dpr), int(r.top / dpr), int((r.right - r.left) / dpr), int((r.bottom - r.top) / dpr), false, ++m_seq, true, nextHwnd);
}
