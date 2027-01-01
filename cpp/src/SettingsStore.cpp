#include "SettingsStore.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>

QString SettingsStore::rootDir() {
    // Support running from cpp/build/KotoneShell.exe OR root/KotoneShell.exe
    QDir d(QCoreApplication::applicationDirPath());
    if (d.exists(QStringLiteral("qml/Main.qml"))) {
        return d.absolutePath();
    }
    if (d.cdUp() && d.exists(QStringLiteral("qml/Main.qml"))) {
        return d.absolutePath();
    }
    if (d.cdUp() && d.exists(QStringLiteral("qml/Main.qml"))) {
        return d.absolutePath();
    }
    return QStringLiteral("C:/P3R linux port");
}

QString SettingsStore::settingsPath() {
    return QDir(rootDir()).filePath(QStringLiteral("settings.json"));
}

QMap<QString, QString> SettingsStore::defaultHotkeys() {
    return {
        {QStringLiteral("dialogue"), QStringLiteral("Alt+Q")},
        {QStringLiteral("search"),   QStringLiteral("Alt+Space")},
        {QStringLiteral("calendar"), QStringLiteral("Alt+C")},
        {QStringLiteral("clock"),    QStringLiteral("Alt+T")},
        {QStringLiteral("media"),    QStringLiteral("Alt+M")},
    };
}

ShellSettings SettingsStore::load() {
    ShellSettings s;
    s.hotkeys = defaultHotkeys();

    QFile f(settingsPath());
    if (!f.open(QIODevice::ReadOnly)) {
        return s;
    }
    const auto doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject()) {
        return s;
    }
    const QJsonObject o = doc.object();
    const QString protag = o.value(QStringLiteral("protagonist")).toString().trimmed().toLower();
    if (protag == QLatin1String("kotone") || protag == QLatin1String("makoto")) {
        s.protagonist = protag;
    }
    const QString mode = o.value(QStringLiteral("themeMode")).toString().trimmed().toLower();
    if (mode == QLatin1String("schedule") || mode == QLatin1String("pink") || mode == QLatin1String("darkhour")) {
        s.themeMode = mode;
    }
    if (o.contains(QStringLiteral("darkHourStart"))) {
        const int v = o.value(QStringLiteral("darkHourStart")).toInt(s.darkHourStart);
        if (v >= 0 && v <= 23) s.darkHourStart = v;
    }
    if (o.contains(QStringLiteral("darkHourEnd"))) {
        const int v = o.value(QStringLiteral("darkHourEnd")).toInt(s.darkHourEnd);
        if (v >= 0 && v <= 23) s.darkHourEnd = v;
    }
    if (o.value(QStringLiteral("replaceWinKey")).isBool()) s.replaceWinKey = o.value(QStringLiteral("replaceWinKey")).toBool();
    if (o.value(QStringLiteral("customAltTab")).isBool()) s.customAltTab = o.value(QStringLiteral("customAltTab")).toBool();
    if (o.contains(QStringLiteral("wipeDurationMs"))) {
        s.wipeDurationMs = qBound(120, o.value(QStringLiteral("wipeDurationMs")).toInt(s.wipeDurationMs), 800);
    }
    if (o.value(QStringLiteral("sfxEnabled")).isBool()) s.sfxEnabled = o.value(QStringLiteral("sfxEnabled")).toBool();
    if (o.value(QStringLiteral("hideTaskbar")).isBool()) s.hideTaskbar = o.value(QStringLiteral("hideTaskbar")).toBool();
    if (o.value(QStringLiteral("autoHzOnBattery")).isBool()) s.autoHzOnBattery = o.value(QStringLiteral("autoHzOnBattery")).toBool();
    if (o.value(QStringLiteral("fuukaCallouts")).isBool()) s.fuukaCallouts = o.value(QStringLiteral("fuukaCallouts")).toBool();

    const QString vibe = o.value(QStringLiteral("fuukaVibe")).toString().trimmed().toLower();
    if (vibe == QLatin1String("navigator") || vibe == QLatin1String("rank10")) {
        s.fuukaVibe = vibe;
    }
    if (o.value(QStringLiteral("fuukaCustomPrompt")).isString()) {
        s.fuukaCustomPrompt = o.value(QStringLiteral("fuukaCustomPrompt")).toString();
    }
    if (o.value(QStringLiteral("fuukaVoiceEnabled")).isBool()) {
        s.fuukaVoiceEnabled = o.value(QStringLiteral("fuukaVoiceEnabled")).toBool();
    }

    const QJsonObject hk = o.value(QStringLiteral("hotkeys")).toObject();
    for (auto it = s.hotkeys.begin(); it != s.hotkeys.end(); ++it) {
        const QString val = hk.value(it.key()).toString().trimmed();
        if (!val.isEmpty()) {
            it.value() = val;
        }
    }
    return s;
}

void SettingsStore::save(const ShellSettings &s) {
    QJsonObject o;
    o.insert(QStringLiteral("protagonist"), (s.protagonist == QLatin1String("makoto")) ? QStringLiteral("makoto") : QStringLiteral("kotone"));
    o.insert(QStringLiteral("themeMode"), s.themeMode);
    o.insert(QStringLiteral("darkHourStart"), (s.darkHourStart % 24 + 24) % 24);
    o.insert(QStringLiteral("darkHourEnd"), (s.darkHourEnd % 24 + 24) % 24);
    o.insert(QStringLiteral("replaceWinKey"), s.replaceWinKey);
    o.insert(QStringLiteral("customAltTab"), s.customAltTab);
    o.insert(QStringLiteral("wipeDurationMs"), qBound(120, s.wipeDurationMs, 800));
    o.insert(QStringLiteral("sfxEnabled"), s.sfxEnabled);
    o.insert(QStringLiteral("hideTaskbar"), s.hideTaskbar);
    o.insert(QStringLiteral("autoHzOnBattery"), s.autoHzOnBattery);
    o.insert(QStringLiteral("fuukaCallouts"), s.fuukaCallouts);
    o.insert(QStringLiteral("fuukaVibe"), (s.fuukaVibe == QLatin1String("rank10")) ? QStringLiteral("rank10") : QStringLiteral("navigator"));
    o.insert(QStringLiteral("fuukaCustomPrompt"), s.fuukaCustomPrompt);
    o.insert(QStringLiteral("fuukaVoiceEnabled"), s.fuukaVoiceEnabled);

    QJsonObject hk;
    for (auto it = s.hotkeys.constBegin(); it != s.hotkeys.constEnd(); ++it) {
        hk.insert(it.key(), it.value());
    }
    o.insert(QStringLiteral("hotkeys"), hk);

    QFile f(settingsPath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(o).toJson(QJsonDocument::Indented));
    }
}

bool SettingsStore::isHourInRange(int hour, int startHour, int endHour) {
    if (startHour == endHour) return false;
    if (startHour < endHour) return hour >= startHour && hour < endHour;
    return hour >= startHour || hour < endHour;
}
