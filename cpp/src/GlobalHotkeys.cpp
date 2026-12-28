#include "GlobalHotkeys.h"

#include <QStringList>
#include <windows.h>

GlobalHotkeyManager::GlobalHotkeyManager(QCoreApplication *app, QObject *parent)
    : QObject(parent), m_app(app) {
    if (m_app) {
        m_app->installNativeEventFilter(this);
    }
}

GlobalHotkeyManager::~GlobalHotkeyManager() {
    unregisterAll();
}

std::pair<unsigned int, unsigned int> GlobalHotkeyManager::parseHotkey(const QString &combo) {
    const QStringList parts = combo.split('+', Qt::SkipEmptyParts);
    if (parts.isEmpty()) return {0, 0};

    unsigned int mods = 0;
    QString keyTok;
    for (const QString &raw : parts) {
        const QString up = raw.trimmed().toUpper();
        if (up == QLatin1String("ALT")) mods |= MOD_ALT;
        else if (up == QLatin1String("CTRL") || up == QLatin1String("CONTROL")) mods |= MOD_CONTROL;
        else if (up == QLatin1String("SHIFT")) mods |= MOD_SHIFT;
        else if (up == QLatin1String("WIN") || up == QLatin1String("META") || up == QLatin1String("SUPER")) mods |= MOD_WIN;
        else keyTok = up;
    }
    if (keyTok.isEmpty()) return {0, 0};

    static const QHash<QString, unsigned int> named = {
        {QStringLiteral("SPACE"), VK_SPACE},
        {QStringLiteral("TAB"), VK_TAB},
        {QStringLiteral("ENTER"), VK_RETURN},
        {QStringLiteral("RETURN"), VK_RETURN},
        {QStringLiteral("BACKSPACE"), VK_BACK},
        {QStringLiteral("INSERT"), VK_INSERT},
        {QStringLiteral("DELETE"), VK_DELETE},
        {QStringLiteral("HOME"), VK_HOME},
        {QStringLiteral("END"), VK_END},
        {QStringLiteral("PGUP"), VK_PRIOR},
        {QStringLiteral("PGDN"), VK_NEXT},
        {QStringLiteral("UP"), VK_UP},
        {QStringLiteral("DOWN"), VK_DOWN},
        {QStringLiteral("LEFT"), VK_LEFT},
        {QStringLiteral("RIGHT"), VK_RIGHT},
        {QStringLiteral("`"), 0xC0},
        {QStringLiteral("TILDE"), 0xC0},
        {QStringLiteral("-"), 0xBD},
        {QStringLiteral("="), 0xBB},
        {QStringLiteral("["), 0xDB},
        {QStringLiteral("]"), 0xDD},
        {QStringLiteral(";"), 0xBA},
        {QStringLiteral("'"), 0xDE},
        {QStringLiteral(","), 0xBC},
        {QStringLiteral("."), 0xBE},
        {QStringLiteral("/"), 0xBF},
        {QStringLiteral("\\"), 0xDC},
    };

    unsigned int vk = 0;
    if (named.contains(keyTok)) {
        vk = named.value(keyTok);
    } else if (keyTok.startsWith('F') && keyTok.size() <= 3) {
        bool ok = false;
        const int fnum = keyTok.mid(1).toInt(&ok);
        if (ok && fnum >= 1 && fnum <= 12) vk = 0x6F + fnum;
    } else if (keyTok.size() == 1) {
        const QChar c = keyTok.at(0);
        if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) {
            vk = static_cast<unsigned int>(c.unicode());
        }
    }

    if (vk == 0) return {0, 0};
    const bool isFnKey = (vk >= VK_F1 && vk <= VK_F12);
    if (mods == 0 && !isFnKey) return {0, 0};
    return {mods, vk};
}

bool GlobalHotkeyManager::registerKey(const QString &name, unsigned int modifiers, unsigned int vk) {
    const int id = m_nextId++;
    if (RegisterHotKey(nullptr, id, modifiers | MOD_NOREPEAT, vk)) {
        m_idToName.insert(id, name);
        return true;
    }
    return false;
}

bool GlobalHotkeyManager::registerCombo(const QString &name, const QString &combo) {
    const auto [mods, vk] = parseHotkey(combo);
    if (vk == 0) return false;
    return registerKey(name, mods, vk);
}

void GlobalHotkeyManager::clearBindings() {
    for (auto it = m_idToName.constBegin(); it != m_idToName.constEnd(); ++it) {
        UnregisterHotKey(nullptr, it.key());
    }
    m_idToName.clear();
}

void GlobalHotkeyManager::unregisterAll() {
    clearBindings();
    if (m_app) {
        m_app->removeNativeEventFilter(this);
        m_app = nullptr;
    }
}

bool GlobalHotkeyManager::nativeEventFilter(const QByteArray &eventType, void *message, qintptr *) {
    if (eventType == "windows_generic_MSG" || eventType == "windows_dispatcher_MSG") {
        auto *msg = static_cast<MSG *>(message);
        if (msg && msg->message == WM_HOTKEY) {
            const int id = static_cast<int>(msg->wParam);
            const auto it = m_idToName.constFind(id);
            if (it != m_idToName.constEnd()) {
                emit triggered(it.value());
                return true;
            }
        }
    }
    return false;
}
