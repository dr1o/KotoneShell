#pragma once

#include <QAbstractNativeEventFilter>
#include <QCoreApplication>
#include <QHash>
#include <QObject>
#include <QString>
#include <utility>

class GlobalHotkeyManager : public QObject, public QAbstractNativeEventFilter {
    Q_OBJECT
public:
    explicit GlobalHotkeyManager(QCoreApplication *app, QObject *parent = nullptr);
    ~GlobalHotkeyManager() override;

    static std::pair<unsigned int, unsigned int> parseHotkey(const QString &combo);

    bool registerKey(const QString &name, unsigned int modifiers, unsigned int vk);
    bool registerCombo(const QString &name, const QString &combo);
    void clearBindings();
    void unregisterAll();

    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

signals:
    void triggered(const QString &name);

private:
    QCoreApplication *m_app = nullptr;
    QHash<int, QString> m_idToName;
    int m_nextId = 100;
};
