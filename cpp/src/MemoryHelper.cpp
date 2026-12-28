#include "MemoryHelper.h"

#include <QDebug>
#include <windows.h>
#include <psapi.h>

MemoryHelper::MemoryHelper(QQmlApplicationEngine *engine, QObject *parent)
    : QObject(parent), m_engine(engine) {}

void MemoryHelper::reclaimIdleMemory() {
    if (m_engine) {
        m_engine->trimComponentCache();
        m_engine->collectGarbage();
    }
    EmptyWorkingSet(GetCurrentProcess());
}
