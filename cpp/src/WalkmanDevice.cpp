#include "WalkmanDevice.h"

#include <QFileDialog>
#include <QProcess>
#include <QStandardPaths>
#include <thread>

WalkmanDevice::WalkmanDevice(QObject *parent) : QObject(parent) {
    refresh();
}

void WalkmanDevice::refresh() {
    if (m_busy.exchange(true)) return;
    std::thread([this]() {
        QProcess p;
        p.start(QStringLiteral("powershell"), {
            QStringLiteral("-NoProfile"), QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"),
            QStringLiteral("-Command"),
            QStringLiteral("(Get-PnpDevice -Class WPD -Status OK -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match 'WALKMAN|NWZ' } | Select-Object -First 1).FriendlyName")
        });
        bool conn = false;
        QString name = QStringLiteral("WALKMAN NWZ-B173F");
        if (p.waitForFinished(2500)) {
            const QString out = QString::fromUtf8(p.readAllStandardOutput()).trimmed();
            if (!out.isEmpty()) {
                conn = true;
                name = out;
            }
        } else if (p.state() != QProcess::NotRunning) {
            p.kill();
            p.waitForFinished(500);
        }
        QMetaObject::invokeMethod(this, [this, conn, name]() {
            const bool changed = (conn != m_connected || name != m_deviceName);
            m_connected = conn;
            m_deviceName = name;
            m_busy.store(false);
            if (changed) emit deviceChanged();
        }, Qt::QueuedConnection);
    }).detach();
}

void WalkmanDevice::openMusicFolder() {
    QProcess::startDetached(QStringLiteral("explorer.exe"), {QStringLiteral("shell:MyComputerFolder")});
}

void WalkmanDevice::transferMusic() {
    const QString startDir = QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
    const QStringList files = QFileDialog::getOpenFileNames(
        nullptr, QStringLiteral("Select Audio Files for WALKMAN"), startDir,
        QStringLiteral("Audio (*.mp3 *.wma *.wav *.flac);;All Files (*.*)"));
    if (files.isEmpty()) return;
    m_statusText = QStringLiteral("Selected %1 file(s)").arg(files.size());
    emit statusChanged();
}
