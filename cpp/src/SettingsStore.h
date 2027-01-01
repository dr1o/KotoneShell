#pragma once

#include <QMap>
#include <QString>

struct ShellSettings {
    QString protagonist = QStringLiteral("kotone");
    QString themeMode = QStringLiteral("schedule");
    int darkHourStart = 21;
    int darkHourEnd = 5;
    bool replaceWinKey = true;
    bool customAltTab = true;
    int wipeDurationMs = 390;
    bool sfxEnabled = true;
    bool hideTaskbar = true;
    bool autoHzOnBattery = true;
    bool fuukaCallouts = true;
    QString fuukaVibe = QStringLiteral("navigator");
    QString fuukaCustomPrompt;
    bool fuukaVoiceEnabled = true;
    QMap<QString, QString> hotkeys;
};

class SettingsStore {
public:
    static QString rootDir();
    static QString settingsPath();
    static QMap<QString, QString> defaultHotkeys();
    static ShellSettings load();
    static void save(const ShellSettings &s);
    static bool isHourInRange(int hour, int startHour, int endHour);
};
