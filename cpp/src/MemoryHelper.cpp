#include "MemoryHelper.h"

#include <windows.h>
#include <psapi.h>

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
