#include "TaskManager.h"

#include <QFileInfo>
#include <QProcess>
#include <algorithm>
#include <cmath>
#include <thread>
#include <windows.h>
#include <tlhelp32.h>
#include <psapi.h>

static quint64 ftToU64(const FILETIME &ft) {
    return (static_cast<quint64>(ft.dwHighDateTime) << 32) | ft.dwLowDateTime;
}

TaskManagerBackend::TaskManagerBackend(QObject *parent)
    : QObject(parent), m_myPid(GetCurrentProcessId()) {
    m_timer.setInterval(1800);
    connect(&m_timer, &QTimer::timeout, this, &TaskManagerBackend::refresh);
    FILETIME id{}, kr{}, us{};
    if (GetSystemTimes(&id, &kr, &us)) {
        m_prevIdle = ftToU64(id);
        m_prevKernel = ftToU64(kr);
        m_prevUser = ftToU64(us);
    }
    m_prevSampleTick = GetTickCount64();
}

void TaskManagerBackend::setStatus(const QString &msg) {
    if (m_statusMsg != msg) {
        m_statusMsg = msg;
        emit statusChanged();
    }
}

void TaskManagerBackend::setActive(bool active) {
    if (active) {
        setStatus(QString());
        refresh();
        if (!m_timer.isActive()) m_timer.start();
    } else {
        if (m_timer.isActive()) m_timer.stop();
    }
}

void TaskManagerBackend::setSortMode(const QString &mode) {
    const QString m = mode.trimmed().toLower();
    if ((m == QLatin1String("cpu") || m == QLatin1String("ram") || m == QLatin1String("name")) && m != m_sortMode) {
        m_sortMode = m;
        refresh();
    }
}

void TaskManagerBackend::setFilterText(const QString &query) {
    const QString q = query.trimmed().toLower();
    if (q != m_filterText) {
        m_filterText = q;
        refresh();
    }
}

void TaskManagerBackend::refresh() {
    if (m_busy.exchange(true)) return;
    std::thread(&TaskManagerBackend::sampleWorker, this).detach();
}

void TaskManagerBackend::sampleWorker() {
    int cpuPct = m_cpuPct;
    FILETIME id{}, kr{}, us{};
    if (GetSystemTimes(&id, &kr, &us)) {
        const quint64 idle = ftToU64(id), kern = ftToU64(kr), user = ftToU64(us);
        const quint64 dIdle = idle - m_prevIdle;
        const quint64 dTotal = (kern - m_prevKernel) + (user - m_prevUser);
        if (dTotal > 0) {
            cpuPct = qBound(0, static_cast<int>(std::lround(100.0 * (1.0 - double(dIdle) / double(dTotal)))), 100);
        }
        m_prevIdle = idle; m_prevKernel = kern; m_prevUser = user;
    }

    MEMORYSTATUSEX ms{};
    ms.dwLength = sizeof(ms);
    int ramPct = 0;
    QString ramText = QStringLiteral("0.0 / 0.0 GB");
    if (GlobalMemoryStatusEx(&ms)) {
        ramPct = static_cast<int>(ms.dwMemoryLoad);
        const double totGb = double(ms.ullTotalPhys) / (1024.0 * 1024.0 * 1024.0);
        const double usedGb = double(ms.ullTotalPhys - ms.ullAvailPhys) / (1024.0 * 1024.0 * 1024.0);
        ramText = QStringLiteral("%1 / %2 GB").arg(usedGb, 0, 'f', 1).arg(totGb, 0, 'f', 1);
    }

    const quint64 upSecs = GetTickCount64() / 1000ULL;
    const QString upText = QStringLiteral("%1h %2m").arg(upSecs / 3600).arg((upSecs % 3600) / 60, 2, 10, QChar('0'));

    bool hasGpu = m_hasGpu;
    QString gpuName = m_gpuName;
    int gpuTemp = m_gpuTemp;
    int gpuUtil = m_gpuUtil;
    QString gpuVram = m_gpuVramText;
    {
        QProcess gp;
        gp.start(QStringLiteral("nvidia-smi"), {
            QStringLiteral("--query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total"),
            QStringLiteral("--format=csv,noheader,nounits")
        });
        if (gp.waitForFinished(1200)) {
            const QString line = QString::fromUtf8(gp.readAllStandardOutput()).trimmed().section('\n', 0, 0);
            const QStringList p = line.split(',');
            if (p.size() >= 5) {
                hasGpu = true;
                gpuName = p[0].trimmed().replace(QStringLiteral("NVIDIA GeForce "), QString()).replace(QStringLiteral(" Laptop GPU"), QString());
                gpuTemp = static_cast<int>(std::lround(p[1].trimmed().toDouble()));
                gpuUtil = static_cast<int>(std::lround(p[2].trimmed().toDouble()));
                gpuVram = QStringLiteral("%1 / %2 MB").arg(static_cast<int>(std::lround(p[3].trimmed().toDouble())))
                                                      .arg(static_cast<int>(std::lround(p[4].trimmed().toDouble())));
            }
        }
    }

    SYSTEM_INFO si{};
    GetSystemInfo(&si);
    const double nCpu = std::max(1.0, double(si.dwNumberOfProcessors));
    const quint64 nowTick = GetTickCount64();
    const double elapsed100ns = std::max(1.0, double(nowTick - m_prevSampleTick) * 10000.0);
    m_prevSampleTick = nowTick;

    struct Row { unsigned long pid; QString name; double cpu; double ramMb; QString exe; };
    std::vector<Row> rows;
    QHash<unsigned long, quint64> nextTimes;
    int totalProcs = 0;
    const QString filter = m_filterText;

    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap != INVALID_HANDLE_VALUE) {
        PROCESSENTRY32W pe{};
        pe.dwSize = sizeof(pe);
        if (Process32FirstW(snap, &pe)) {
            do {
                ++totalProcs;
                const unsigned long pid = pe.th32ProcessID;
                if (pid <= 4) continue;
                const QString name = QString::fromWCharArray(pe.szExeFile);
                if (!filter.isEmpty() && !name.toLower().contains(filter)) continue;

                double ramMb = 0.0;
                double cpuVal = 0.0;
                QString exePath;
                if (HANDLE hp = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_VM_READ, FALSE, pid)) {
                    PROCESS_MEMORY_COUNTERS pmc{};
                    if (GetProcessMemoryInfo(hp, &pmc, sizeof(pmc))) {
                        ramMb = double(pmc.WorkingSetSize) / (1024.0 * 1024.0);
                    }
                    FILETIME ct{}, et{}, kt{}, ut{};
                    if (GetProcessTimes(hp, &ct, &et, &kt, &ut)) {
                        const quint64 tot = ftToU64(kt) + ftToU64(ut);
                        nextTimes.insert(pid, tot);
                        if (m_prevProcTime.contains(pid)) {
                            const quint64 d = tot - m_prevProcTime.value(pid);
                            cpuVal = std::min(100.0, (double(d) / (elapsed100ns * nCpu)) * 100.0);
                        }
                    }
                    wchar_t buf[MAX_PATH]{};
                    DWORD sz = MAX_PATH;
                    if (QueryFullProcessImageNameW(hp, 0, buf, &sz)) {
                        exePath = QString::fromWCharArray(buf, static_cast<int>(sz));
                    }
                    CloseHandle(hp);
                }
                rows.push_back({pid, name, std::round(cpuVal * 10.0) / 10.0, std::round(ramMb * 10.0) / 10.0, exePath});
            } while (Process32NextW(snap, &pe));
        }
        CloseHandle(snap);
    }
    m_prevProcTime = std::move(nextTimes);

    const QString sm = m_sortMode;
    std::sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
        if (sm == QLatin1String("cpu")) return a.cpu != b.cpu ? a.cpu > b.cpu : a.ramMb > b.ramMb;
        if (sm == QLatin1String("name")) return a.name.toLower() < b.name.toLower();
        return a.ramMb != b.ramMb ? a.ramMb > b.ramMb : a.cpu > b.cpu;
    });

    QVariantList out;
    const size_t lim = std::min<size_t>(rows.size(), 60);
    out.reserve(static_cast<qsizetype>(lim));
    for (size_t i = 0; i < lim; ++i) {
        const auto &r = rows[i];
        out.push_back(QVariantMap{
            {QStringLiteral("pid"), static_cast<qint64>(r.pid)},
            {QStringLiteral("name"), r.name},
            {QStringLiteral("cpu"), r.cpu},
            {QStringLiteral("ramMb"), r.ramMb},
            {QStringLiteral("exePath"), r.exe},
            {QStringLiteral("isSelf"), r.pid == m_myPid},
        });
    }

    QMetaObject::invokeMethod(this, [=, this]() {
        m_cpuPct = cpuPct;
        m_ramPct = ramPct;
        m_ramText = ramText;
        m_hasGpu = hasGpu;
        m_gpuName = gpuName;
        m_gpuTemp = gpuTemp;
        m_gpuUtil = gpuUtil;
        m_gpuVramText = gpuVram;
        m_procCount = totalProcs;
        m_uptimeText = upText;
        m_processes = out;
        m_busy.store(false);
        emit snapshotReady();
    }, Qt::QueuedConnection);
}

void TaskManagerBackend::endTask(qint64 pid) {
    if (pid <= 4 || static_cast<unsigned long>(pid) == m_myPid) {
        setStatus(QStringLiteral("Protected system process"));
        return;
    }
    std::thread([this, pid]() {
        bool ok = false;
        if (HANDLE hp = OpenProcess(PROCESS_TERMINATE, FALSE, static_cast<DWORD>(pid))) {
            ok = TerminateProcess(hp, 1) != 0;
            CloseHandle(hp);
        }
        QMetaObject::invokeMethod(this, [this, pid, ok]() {
            setStatus(ok ? QStringLiteral("Terminated PID %1").arg(pid)
                         : QStringLiteral("Could not end PID %1: access denied").arg(pid));
            refresh();
        }, Qt::QueuedConnection);
    }).detach();
}

void TaskManagerBackend::openFileLocation(const QString &exePath) {
    if (exePath.isEmpty() || !QFileInfo::exists(exePath)) {
        setStatus(QStringLiteral("Executable path unavailable"));
        return;
    }
    QProcess::startDetached(QStringLiteral("explorer.exe"), {QStringLiteral("/select,%1").arg(exePath)});
}

void TaskManagerBackend::restartExplorer() {
    setStatus(QStringLiteral("Restarting Windows Explorer..."));
    std::thread([this]() {
        QProcess::execute(QStringLiteral("taskkill"), {QStringLiteral("/f"), QStringLiteral("/im"), QStringLiteral("explorer.exe")});
        QProcess::startDetached(QStringLiteral("explorer.exe"), {});
        QMetaObject::invokeMethod(this, [this]() {
            setStatus(QStringLiteral("Windows Explorer restarted!"));
        }, Qt::QueuedConnection);
    }).detach();
}
