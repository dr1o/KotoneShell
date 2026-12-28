#include "Notifications.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <algorithm>
#include <thread>

NotificationsBackend::NotificationsBackend(QObject *parent) : QObject(parent) {
    // Relaxed 60s Action Center sync off the UI thread + instant refresh when Mail opens (upgraded to WinRT event listener in Phase C)
    m_pollTimer.setInterval(60000);
    connect(&m_pollTimer, &QTimer::timeout, this, &NotificationsBackend::refresh);
    m_pollTimer.start();
    QTimer::singleShot(2500, this, [this]() {
        if (!m_busy.exchange(true)) {
            std::thread(&NotificationsBackend::fetchWorker, this, true).detach();
        }
    });
}

void NotificationsBackend::refresh() {
    if (m_busy.exchange(true)) return;
    std::thread(&NotificationsBackend::fetchWorker, this, false).detach();
}

void NotificationsBackend::fetchWorker(bool initial) {
    const QString ps = QStringLiteral(
        "Add-Type -AssemblyName System.Runtime.WindowsRuntime; "
        "$null = [Windows.UI.Notifications.Management.UserNotificationListener,Windows.UI.Notifications,ContentType=WindowsRuntime]; "
        "$null = [Windows.UI.Notifications.NotificationKinds,Windows.UI.Notifications,ContentType=WindowsRuntime]; "
        "$null = [Windows.UI.Notifications.KnownNotificationBindings,Windows.UI.Notifications,ContentType=WindowsRuntime]; "
        "$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]; "
        "$l = [Windows.UI.Notifications.Management.UserNotificationListener]::Current; "
        "$t = $asTask.MakeGenericMethod([System.Collections.Generic.IReadOnlyList[Windows.UI.Notifications.UserNotification]]).Invoke($null, @($l.GetNotificationsAsync([Windows.UI.Notifications.NotificationKinds]::Toast))); "
        "$t.Wait(); "
        "$out = @(); "
        "foreach ($n in $t.Result) { "
        "  $app = if ($n.AppInfo -and $n.AppInfo.DisplayInfo) { $n.AppInfo.DisplayInfo.DisplayName } else { 'Windows' }; "
        "  $b = $n.Notification.Visual.GetBinding([Windows.UI.Notifications.KnownNotificationBindings]::ToastGeneric); "
        "  $txts = @(); if ($b) { foreach ($e in $b.GetTextElements()) { if ($e.Text) { $txts += $e.Text.Trim() } } }; "
        "  $title = if ($txts.Count -gt 0) { $txts[0] } else { $app }; "
        "  $body = if ($txts.Count -gt 1) { ($txts[1..($txts.Count-1)] -join ' · ') } else { '' }; "
        "  $out += [PSCustomObject]@{ id = [int64]$n.Id; appName = $app; title = $title; body = $body; timeStr = $n.CreationTime.LocalDateTime.ToString('HH:mm') }; "
        "}; $out | ConvertTo-Json -Compress");

    QProcess p;
    p.start(QStringLiteral("powershell"), {QStringLiteral("-NoProfile"), QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"), QStringLiteral("-Command"), ps});
    QVariantList parsed;
    qint64 maxId = 0;

    if (p.waitForFinished(4500)) {
        const QByteArray raw = p.readAllStandardOutput().trimmed();
        if (!raw.isEmpty()) {
            const auto doc = QJsonDocument::fromJson(raw);
            QJsonArray arr = doc.isArray() ? doc.array() : (doc.isObject() ? QJsonArray{doc.object()} : QJsonArray{});
            for (const auto &v : arr) {
                const QJsonObject o = v.toObject();
                const qint64 nid = o.value(QStringLiteral("id")).toInteger();
                if (nid > maxId) maxId = nid;
                const QString app = o.value(QStringLiteral("appName")).toString(QStringLiteral("Windows"));
                parsed.push_back(QVariantMap{
                    {QStringLiteral("id"), nid},
                    {QStringLiteral("appName"), app},
                    {QStringLiteral("initial"), app.isEmpty() ? QStringLiteral("!") : app.left(1).toUpper()},
                    {QStringLiteral("title"), o.value(QStringLiteral("title")).toString()},
                    {QStringLiteral("body"), o.value(QStringLiteral("body")).toString()},
                    {QStringLiteral("timeStr"), o.value(QStringLiteral("timeStr")).toString()},
                });
            }
        }
    } else if (p.state() != QProcess::NotRunning) {
        p.kill();
        p.waitForFinished(500);
    }

    std::sort(parsed.begin(), parsed.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(QStringLiteral("id")).toLongLong() > b.toMap().value(QStringLiteral("id")).toLongLong();
    });
    const int total = parsed.size();
    if (parsed.size() > 40) parsed.resize(40);

    QMetaObject::invokeMethod(this, [this, parsed, total, maxId, initial]() {
        const bool isNew = (!initial) && (maxId > m_lastMaxId) && (total > 0);
        if (maxId > m_lastMaxId) m_lastMaxId = maxId;
        m_items = parsed;
        m_unreadCount = total;
        m_busy.store(false);
        emit notificationsChanged();
        if (isNew) emit newNotificationArrived();
    }, Qt::QueuedConnection);
}

void NotificationsBackend::dismiss(qint64 notifId) {
    std::thread([this, notifId]() {
        const QString ps = QStringLiteral(
            "Add-Type -AssemblyName System.Runtime.WindowsRuntime; "
            "$null = [Windows.UI.Notifications.Management.UserNotificationListener,Windows.UI.Notifications,ContentType=WindowsRuntime]; "
            "[Windows.UI.Notifications.Management.UserNotificationListener]::Current.RemoveNotification(%1)").arg(notifId);
        QProcess::execute(QStringLiteral("powershell"), {QStringLiteral("-NoProfile"), QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"), QStringLiteral("-Command"), ps});
        QMetaObject::invokeMethod(this, &NotificationsBackend::refresh, Qt::QueuedConnection);
    }).detach();
}

void NotificationsBackend::clearAll() {
    std::thread([this]() {
        const QString ps = QStringLiteral(
            "Add-Type -AssemblyName System.Runtime.WindowsRuntime; "
            "$null = [Windows.UI.Notifications.Management.UserNotificationListener,Windows.UI.Notifications,ContentType=WindowsRuntime]; "
            "[Windows.UI.Notifications.Management.UserNotificationListener]::Current.ClearNotifications()");
        QProcess::execute(QStringLiteral("powershell"), {QStringLiteral("-NoProfile"), QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"), QStringLiteral("-Command"), ps});
        QMetaObject::invokeMethod(this, &NotificationsBackend::refresh, Qt::QueuedConnection);
    }).detach();
}
