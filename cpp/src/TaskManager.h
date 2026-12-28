#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <atomic>

class TaskManagerBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(int cpuPercent READ cpuPercent NOTIFY snapshotReady)
    Q_PROPERTY(int ramPercent READ ramPercent NOTIFY snapshotReady)
    Q_PROPERTY(QString ramText READ ramText NOTIFY snapshotReady)
    Q_PROPERTY(bool hasGpu READ hasGpu NOTIFY snapshotReady)
    Q_PROPERTY(QString gpuName READ gpuName NOTIFY snapshotReady)
    Q_PROPERTY(int gpuTemp READ gpuTemp NOTIFY snapshotReady)
    Q_PROPERTY(int gpuUtil READ gpuUtil NOTIFY snapshotReady)
    Q_PROPERTY(QString gpuVramText READ gpuVramText NOTIFY snapshotReady)
    Q_PROPERTY(int processCount READ processCount NOTIFY snapshotReady)
    Q_PROPERTY(QString uptimeText READ uptimeText NOTIFY snapshotReady)
    Q_PROPERTY(QString sortMode READ sortMode NOTIFY snapshotReady)
    Q_PROPERTY(QVariantList processes READ processes NOTIFY snapshotReady)
    Q_PROPERTY(QString statusMsg READ statusMsg NOTIFY statusChanged)
public:
    explicit TaskManagerBackend(QObject *parent = nullptr);

    int cpuPercent() const { return m_cpuPct; }
    int ramPercent() const { return m_ramPct; }
    QString ramText() const { return m_ramText; }
    bool hasGpu() const { return m_hasGpu; }
    QString gpuName() const { return m_gpuName; }
    int gpuTemp() const { return m_gpuTemp; }
    int gpuUtil() const { return m_gpuUtil; }
    QString gpuVramText() const { return m_gpuVramText; }
    int processCount() const { return m_procCount; }
    QString uptimeText() const { return m_uptimeText; }
    QString sortMode() const { return m_sortMode; }
    QVariantList processes() const { return m_processes; }
    QString statusMsg() const { return m_statusMsg; }

    Q_INVOKABLE void setActive(bool active);
    Q_INVOKABLE void setSortMode(const QString &mode);
    Q_INVOKABLE void setFilterText(const QString &query);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void endTask(qint64 pid);
    Q_INVOKABLE void openFileLocation(const QString &exePath);
    Q_INVOKABLE void restartExplorer();

signals:
    void snapshotReady();
    void statusChanged();

private:
    void setStatus(const QString &msg);
    void sampleWorker();

    int m_cpuPct = 0;
    int m_ramPct = 0;
    QString m_ramText = QStringLiteral("0.0 / 0.0 GB");
    bool m_hasGpu = false;
    QString m_gpuName = QStringLiteral("GPU");
    int m_gpuTemp = 0;
    int m_gpuUtil = 0;
    QString m_gpuVramText;
    int m_procCount = 0;
    QString m_uptimeText;
    QString m_sortMode = QStringLiteral("ram");
    QString m_filterText;
    QVariantList m_processes;
    QString m_statusMsg;
    unsigned long m_myPid = 0;
    std::atomic<bool> m_busy{false};
    QTimer m_timer;
    quint64 m_prevIdle = 0, m_prevKernel = 0, m_prevUser = 0;
    QHash<unsigned long, quint64> m_prevProcTime;
    quint64 m_prevSampleTick = 0;
};
