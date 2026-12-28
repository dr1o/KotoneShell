#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <atomic>

class NotificationsBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(int unreadCount READ unreadCount NOTIFY notificationsChanged)
    Q_PROPERTY(QVariantList notifications READ notifications NOTIFY notificationsChanged)
public:
    explicit NotificationsBackend(QObject *parent = nullptr);

    int unreadCount() const { return m_unreadCount; }
    QVariantList notifications() const { return m_items; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void dismiss(qint64 notifId);
    Q_INVOKABLE void clearAll();

signals:
    void notificationsChanged();
    void newNotificationArrived();

private:
    void fetchWorker(bool initial);

    QVariantList m_items;
    int m_unreadCount = 0;
    qint64 m_lastMaxId = 0;
    std::atomic<bool> m_busy{false};
    QTimer m_pollTimer;
};
