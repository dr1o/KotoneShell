#pragma once

#include <QObject>
#include <QQmlApplicationEngine>

class MemoryHelper : public QObject {
    Q_OBJECT
public:
    explicit MemoryHelper(QQmlApplicationEngine *engine, QObject *parent = nullptr);
    Q_INVOKABLE void reclaimIdleMemory();

private:
    QQmlApplicationEngine *m_engine = nullptr;
};
