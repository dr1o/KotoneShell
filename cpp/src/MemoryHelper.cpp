#include "MemoryHelper.h"

#include <QDebug>
#include <QHash>
#include <QString>
#include <QVector>

#include <windows.h>
#include <psapi.h>
#include <tlhelp32.h>

MemoryHelper::MemoryHelper(QQmlApplicationEngine *engine, QObject *parent)
    : QObject(parent), m_engine(engine) {}

void MemoryHelper::reclaimIdleMemory() {
    // IMPORTANT (Qt 6.12 MSYS2): Do NOT call m_engine->trimComponentCache() here!
    // Evicting the QML component cache in Qt 6.12 breaks subsequent Tier-2 Loader imports
    // ("Cannot install element into protected module 'QtQuick' / qtquick2plugin not found").
    if (m_engine) {
        m_engine->collectGarbage();
    }
    EmptyWorkingSet(GetCurrentProcess());
}

int MemoryHelper::trimBackgroundBloat(bool includePowerToys) {
    struct ProcInfo {
        DWORD pid = 0;
        DWORD parentPid = 0;
        QString nameLower;
    };

    QHash<DWORD, ProcInfo> procs;
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return 0;

    PROCESSENTRY32W pe{};
    pe.dwSize = sizeof(pe);
    if (Process32FirstW(snap, &pe)) {
        do {
            ProcInfo info;
            info.pid = pe.th32ProcessID;
            info.parentPid = pe.th32ParentProcessID;
            info.nameLower = QString::fromWCharArray(pe.szExeFile).toLower();
            procs.insert(info.pid, info);
        } while (Process32NextW(snap, &pe));
    }
    CloseHandle(snap);

    auto hasAncestor = [&](DWORD pid, const QString &targetName) -> bool {
        DWORD cur = pid;
        for (int depth = 0; depth < 8; ++depth) {
            auto it = procs.constFind(cur);
            if (it == procs.constEnd()) return false;
            DWORD ppid = it->parentPid;
            if (ppid == 0 || ppid == cur) return false;
            auto pit = procs.constFind(ppid);
            if (pit == procs.constEnd()) return false;
            if (pit->nameLower == targetName) return true;
            cur = ppid;
        }
        return false;
    };

    QVector<DWORD> toKill;
    for (auto it = procs.constBegin(); it != procs.constEnd(); ++it) {
        const QString &name = it->nameLower;
        bool match = false;
        if (includePowerToys && name.startsWith(QLatin1String("powertoys"))) {
            match = true;
        } else if (name == QLatin1String("searchhost.exe")
                   || name == QLatin1String("startmenuexperiencehost.exe")
                   || name == QLatin1String("widgets.exe")
                   || name == QLatin1String("widgetservice.exe")
                   || name == QLatin1String("crossdeviceresume.exe")
                   || name == QLatin1String("copilot-runtime.exe")) {
            match = true;
        } else if (name == QLatin1String("msedgewebview2.exe")) {
            if (hasAncestor(it->pid, QStringLiteral("searchhost.exe"))
                || hasAncestor(it->pid, QStringLiteral("startmenuexperiencehost.exe"))
                || hasAncestor(it->pid, QStringLiteral("widgets.exe"))
                || hasAncestor(it->pid, QStringLiteral("widgetservice.exe"))) {
                match = true;
            }
        }
        if (match) toKill.append(it->pid);
    }

    int killed = 0;
    for (DWORD pid : toKill) {
        HANDLE h = OpenProcess(PROCESS_TERMINATE, FALSE, pid);
        if (h) {
            if (TerminateProcess(h, 0)) ++killed;
            CloseHandle(h);
        }
    }

    if (killed > 0) {
        qInfo() << "MemoryHelper: trimmed" << killed << "background bloat processes (includePowerToys=" << includePowerToys << ")";
    }
    return killed;
}
