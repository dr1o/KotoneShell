#include "ShellController.h"
#include "GlobalHotkeys.h"

#include <QDateTime>
#include <QProcess>
#include <QTime>
#include <cmath>
#include <thread>
#include <windows.h>

ShellController::ShellController(QObject *parent) : QObject(parent) {
    m_cfg = SettingsStore::load();
    m_darkHourMode = computeDarkHour();
    m_lastHourNotified = QTime::currentTime().hour();
    m_clock.start();

    m_scheduleTimer.setInterval(60000);
    connect(&m_scheduleTimer, &QTimer::timeout, this, &ShellController::evaluateSchedule);
    m_scheduleTimer.start();
}

bool ShellController::computeDarkHour() const {
    if (m_cfg.themeMode == QLatin1String("darkhour")) return true;
    if (m_cfg.themeMode == QLatin1String("pink")) return false;
    return SettingsStore::isHourInRange(QTime::currentTime().hour(), m_cfg.darkHourStart, m_cfg.darkHourEnd);
}

bool ShellController::isFullscreenGame() const {
    return m_fullscreenGuard ? m_fullscreenGuard() : false;
}

void ShellController::setDialogueSubMode(const QString &mode) {
    if (m_dialogueSubMode != mode) {
        m_dialogueSubMode = mode;
        emit dialogueSubModeChanged();
    }
}

void ShellController::closeAllModals(const QString &exceptName) {
    if (exceptName != QLatin1String("searchapp") && m_searchAppOpen) { m_searchAppOpen = false; emit searchAppOpenChanged(); }
    if (exceptName != QLatin1String("calendar") && m_calendarOpen) { m_calendarOpen = false; emit calendarOpenChanged(); }
    if (exceptName != QLatin1String("monthly_calendar") && m_monthlyCalendarOpen) { m_monthlyCalendarOpen = false; emit monthlyCalendarOpenChanged(); }
    if (exceptName != QLatin1String("dialogue") && m_dialogueHubOpen) { m_dialogueHubOpen = false; emit dialogueHubOpenChanged(); }
    if (exceptName != QLatin1String("audio") && m_audioDisplayOpen) { m_audioDisplayOpen = false; emit audioDisplayOpenChanged(); }
    if (exceptName != QLatin1String("network") && m_networkPanelOpen) { m_networkPanelOpen = false; emit networkPanelOpenChanged(); }
    if (exceptName != QLatin1String("mail") && m_mailOverlayOpen) { m_mailOverlayOpen = false; emit mailOverlayOpenChanged(); }
    if (exceptName != QLatin1String("taskmanager") && m_taskManagerOpen) { m_taskManagerOpen = false; emit taskManagerOpenChanged(); }
    if (exceptName != QLatin1String("clipboard") && m_clipboardOpen) { m_clipboardOpen = false; emit clipboardOpenChanged(); }
    if (exceptName != QLatin1String("snip") && m_snipOpen) { m_snipOpen = false; emit snipOpenChanged(); }
}

void ShellController::setSearchAppOpen(bool val) {
    if (val) {
        if (m_dialogueSubMode == QLatin1String("search")) {
            if (m_calendarOpen) { m_calendarOpen = false; emit calendarOpenChanged(); }
            if (m_audioDisplayOpen) { m_audioDisplayOpen = false; emit audioDisplayOpenChanged(); }
        } else {
            closeAllModals(QStringLiteral("searchapp"));
        }
    }
    if (m_searchAppOpen != val) { m_searchAppOpen = val; emit searchAppOpenChanged(); }
}

void ShellController::setCalendarOpen(bool val) {
    if (val) closeAllModals(QStringLiteral("calendar"));
    if (m_calendarOpen != val) { m_calendarOpen = val; emit calendarOpenChanged(); }
}

void ShellController::setDialogueHubOpen(bool val) {
    if (val) closeAllModals(QStringLiteral("dialogue"));
    if (m_dialogueHubOpen != val) { m_dialogueHubOpen = val; emit dialogueHubOpenChanged(); }
}

void ShellController::setAudioDisplayOpen(bool val) {
    if (val && m_dialogueSubMode != QLatin1String("audio")) closeAllModals(QStringLiteral("audio"));
    if (m_audioDisplayOpen != val) { m_audioDisplayOpen = val; emit audioDisplayOpenChanged(); }
}

void ShellController::setNetworkPanelOpen(bool val) {
    if (val && m_dialogueSubMode != QLatin1String("network")) closeAllModals(QStringLiteral("network"));
    if (m_networkPanelOpen != val) { m_networkPanelOpen = val; emit networkPanelOpenChanged(); }
}

void ShellController::setMailOverlayOpen(bool val) {
    if (val) closeAllModals(QStringLiteral("mail"));
    if (m_mailOverlayOpen != val) { m_mailOverlayOpen = val; emit mailOverlayOpenChanged(); }
}

void ShellController::setTaskManagerOpen(bool val) {
    if (val) closeAllModals(QStringLiteral("taskmanager"));
    if (m_taskManagerOpen != val) { m_taskManagerOpen = val; emit taskManagerOpenChanged(); }
}

void ShellController::setClipboardOpen(bool val) {
    if (val) closeAllModals(QStringLiteral("clipboard"));
    if (m_clipboardOpen != val) { m_clipboardOpen = val; emit clipboardOpenChanged(); }
}

void ShellController::setSnipOpen(bool val) {
    if (val) closeAllModals(QStringLiteral("snip"));
    if (m_snipOpen != val) { m_snipOpen = val; emit snipOpenChanged(); }
}

void ShellController::setClockPeekOpen(bool val) {
    if (m_clockPeekOpen != val) { m_clockPeekOpen = val; emit clockPeekOpenChanged(); }
}

void ShellController::setMediaPeekOpen(bool val) {
    if (m_mediaPeekOpen != val) { m_mediaPeekOpen = val; emit mediaPeekOpenChanged(); }
}

void ShellController::setDarkHourMode(bool val) {
    if (m_darkHourMode != val) { m_darkHourMode = val; emit darkHourModeChanged(); }
}

QVariantMap ShellController::hotkeys() const {
    QVariantMap out;
    for (auto it = m_cfg.hotkeys.constBegin(); it != m_cfg.hotkeys.constEnd(); ++it) {
        out.insert(it.key(), it.value());
    }
    return out;
}

void ShellController::clearSearchInitialQuery() {
    if (!m_searchInitialQuery.isEmpty()) {
        m_searchInitialQuery.clear();
        emit searchInitialQueryChanged();
    }
}

void ShellController::closeSearchAppLaunched() {
    m_returnToDialogue = false;
    if (m_searchFromDialogue) { m_searchFromDialogue = false; emit searchFromDialogueChanged(); }
    setDialogueSubMode(QString());
    if (m_searchAppOpen) { m_searchAppOpen = false; emit searchAppOpenChanged(); }
    if (m_dialogueHubOpen) { m_dialogueHubOpen = false; emit dialogueHubOpenChanged(); }
}

void ShellController::openSearchWithQuery(const QString &query) {
    m_returnToDialogue = false;
    if (m_searchFromDialogue) { m_searchFromDialogue = false; emit searchFromDialogueChanged(); }
    setDialogueSubMode(QString());
    m_searchInitialQuery = query;
    emit searchInitialQueryChanged();
    setSearchAppOpen(true);
}

void ShellController::openSearchFromDialogue(const QString &query) {
    m_returnToDialogue = true;
    if (!m_searchFromDialogue) { m_searchFromDialogue = true; emit searchFromDialogueChanged(); }
    setDialogueSubMode(QStringLiteral("search"));
    m_searchInitialQuery = query;
    emit searchInitialQueryChanged();
    setSearchAppOpen(true);
}

void ShellController::openAudioDisplayFromDialogue() {
    m_returnToDialogue = true;
    setDialogueSubMode(QStringLiteral("audio"));
    setAudioDisplayOpen(true);
}

void ShellController::openNetworkFromDialogue() {
    m_returnToDialogue = true;
    setDialogueSubMode(QStringLiteral("network"));
    setNetworkPanelOpen(true);
}

void ShellController::openCalendarFromDialogue() {
    m_returnToDialogue = true;
    setDialogueSubMode(QString());
    setCalendarOpen(true);
}

void ShellController::openMailFromDialogue() {
    m_returnToDialogue = true;
    setDialogueSubMode(QString());
    setMailOverlayOpen(true);
}

void ShellController::openTaskManagerFromDialogue() {
    m_returnToDialogue = true;
    setDialogueSubMode(QString());
    setTaskManagerOpen(true);
}

void ShellController::openClipboardFromDialogue() {
    m_returnToDialogue = true;
    setDialogueSubMode(QString());
    setClipboardOpen(true);
}

void ShellController::onModalClosedCompletely() {
    // Do not bounce back to DialogueHub if another modal (e.g. MonthlyCalendar) is currently open!
    if (m_searchAppOpen || m_calendarOpen || m_monthlyCalendarOpen ||
        m_audioDisplayOpen || m_networkPanelOpen || m_mailOverlayOpen ||
        m_taskManagerOpen || m_clipboardOpen) {
        return;
    }
    if (m_returnToDialogue) {
        m_returnToDialogue = false;
        if (m_searchFromDialogue) { m_searchFromDialogue = false; emit searchFromDialogueChanged(); }
        setDialogueSubMode(QString());
        if (!m_dialogueHubOpen) setDialogueHubOpen(true);
    } else {
        if (m_searchFromDialogue) { m_searchFromDialogue = false; emit searchFromDialogueChanged(); }
        setDialogueSubMode(QString());
    }
}

void ShellController::notifyDialogueActivated() { emit dialogueActivated(); }
void ShellController::toggleSearchApp() { if (!m_searchAppOpen) openSearchWithQuery(QString()); else setSearchAppOpen(false); }
void ShellController::openSearchApp() { openSearchWithQuery(QString()); }
void ShellController::closeSearchApp() { setSearchAppOpen(false); }
void ShellController::toggleCalendar() { if (!m_calendarOpen) m_returnToDialogue = false; setCalendarOpen(!m_calendarOpen); }
void ShellController::openCalendar() { m_returnToDialogue = false; setCalendarOpen(true); }
void ShellController::closeCalendar() { setCalendarOpen(false); }

void ShellController::openMonthlyCalendarFromCalendar() {
    if (m_calendarOpen) { m_calendarOpen = false; emit calendarOpenChanged(); }
    if (!m_monthlyCalendarOpen) { m_monthlyCalendarOpen = true; emit monthlyCalendarOpenChanged(); }
}

void ShellController::closeMonthlyCalendar() {
    if (m_monthlyCalendarOpen) { m_monthlyCalendarOpen = false; emit monthlyCalendarOpenChanged(); }
}

void ShellController::toggleDialogueHub() {
    if (m_searchAppOpen || m_audioDisplayOpen || m_networkPanelOpen || m_mailOverlayOpen ||
        m_taskManagerOpen || m_clipboardOpen || m_calendarOpen || m_monthlyCalendarOpen) {
        m_returnToDialogue = false;
        setDialogueSubMode(QString());
        closeAllModals();
        return;
    }
    setDialogueHubOpen(!m_dialogueHubOpen);
}

void ShellController::openDialogueHub() { m_returnToDialogue = false; setDialogueSubMode(QString()); setDialogueHubOpen(true); }
void ShellController::closeDialogueHub() {
    m_returnToDialogue = false;
    if (m_searchFromDialogue) { m_searchFromDialogue = false; emit searchFromDialogueChanged(); }
    setDialogueSubMode(QString());
    setDialogueHubOpen(false);
}
void ShellController::toggleAudioDisplay() { if (!m_audioDisplayOpen) m_returnToDialogue = false; setAudioDisplayOpen(!m_audioDisplayOpen); }
void ShellController::openAudioDisplay() { m_returnToDialogue = false; setAudioDisplayOpen(true); }
void ShellController::closeAudioDisplay() { setAudioDisplayOpen(false); }
void ShellController::closeNetworkPanel() { setNetworkPanelOpen(false); }
void ShellController::openMailOverlay() { m_returnToDialogue = false; setMailOverlayOpen(true); }
void ShellController::closeMailOverlay() { setMailOverlayOpen(false); }
void ShellController::toggleMailOverlay() { if (!m_mailOverlayOpen) m_returnToDialogue = false; setMailOverlayOpen(!m_mailOverlayOpen); }
void ShellController::openTaskManager() { m_returnToDialogue = false; setTaskManagerOpen(true); }
void ShellController::closeTaskManager() { setTaskManagerOpen(false); }
void ShellController::toggleTaskManager() { if (!m_taskManagerOpen) m_returnToDialogue = false; setTaskManagerOpen(!m_taskManagerOpen); }
void ShellController::closeClipboard() { setClipboardOpen(false); }
void ShellController::toggleClipboard() { if (!m_clipboardOpen) m_returnToDialogue = false; setClipboardOpen(!m_clipboardOpen); }
void ShellController::openSnip() { m_returnToDialogue = false; setSnipOpen(true); }
void ShellController::closeSnip() { setSnipOpen(false); }
void ShellController::toggleClockPeek() { setClockPeekOpen(!m_clockPeekOpen); }
void ShellController::closeClockPeek() { setClockPeekOpen(false); }
void ShellController::toggleMediaPeek() { setMediaPeekOpen(!m_mediaPeekOpen); }
void ShellController::closeMediaPeek() { setMediaPeekOpen(false); }

void ShellController::setMediaBladeHovered(bool hovered) { if (m_mediaBladeHovered != hovered) { m_mediaBladeHovered = hovered; emit mediaBladeHoveredChanged(); } }
void ShellController::setDeviceDockHovered(bool hovered) { if (m_deviceDockHovered != hovered) { m_deviceDockHovered = hovered; emit deviceDockHoveredChanged(); } }
void ShellController::setWindowsDockHovered(bool hovered) { if (m_windowsDockHovered != hovered) { m_windowsDockHovered = hovered; emit windowsDockHoveredChanged(); } }

void ShellController::setAltTabIndex(int idx) { if (m_altTabIndex != idx) { m_altTabIndex = idx; emit altTabIndexChanged(); } }

void ShellController::stepAltTab(int delta, int count) {
    if (count <= 0) return;
    if (!m_altTabOpen) {
        closeAllModals(QStringLiteral("alttab"));
        if (m_altTabFromBottom) { m_altTabFromBottom = false; emit altTabFromBottomChanged(); }
        m_altTabOpen = true;
        m_altTabIndex = (delta > 0 ? 1 : count - 1) % count;
        emit altTabOpenChanged();
        emit altTabIndexChanged();
    } else {
        m_altTabIndex = ((m_altTabIndex + delta) % count + count) % count;
        emit altTabIndexChanged();
    }
}

void ShellController::toggleAltTabOverview(int count) {
    if (m_altTabOpen) {
        closeAltTab();
        return;
    }
    if (count <= 0) return;
    closeAllModals(QStringLiteral("alttab"));
    if (m_altTabFromBottom) { m_altTabFromBottom = false; emit altTabFromBottomChanged(); }
    m_altTabIndex = (count > 1) ? 1 : 0;
    m_altTabOpen = true;
    emit altTabIndexChanged();
    emit altTabOpenChanged();
}

void ShellController::requestAltTabCommit() {
    if (m_altTabOpen) {
        emit altTabCommitRequested();
    }
}

void ShellController::openAltTabFromBottom() {
    if (!m_altTabFromBottom) { m_altTabFromBottom = true; emit altTabFromBottomChanged(); }
    if (!m_altTabOpen) {
        m_altTabIndex = 0;
        m_altTabOpen = true;
        emit altTabIndexChanged();
        emit altTabOpenChanged();
    }
}

void ShellController::closeAltTab() {
    if (m_altTabOpen) { m_altTabOpen = false; emit altTabOpenChanged(); }
}

void ShellController::setProtagonist(const QString &) {
    if (m_cfg.protagonist != QLatin1String("kotone")) {
        m_cfg.protagonist = QStringLiteral("kotone");
        SettingsStore::save(m_cfg);
        emit protagonistChanged();
    }
}

void ShellController::toggleProtagonist() {
    setProtagonist(QStringLiteral("kotone"));
}

void ShellController::setThemeMode(const QString &mode) {
    const QString m = mode.trimmed().toLower();
    if (m != QLatin1String("schedule") && m != QLatin1String("pink") && m != QLatin1String("darkhour")) return;
    if (m_cfg.themeMode != m) {
        m_cfg.themeMode = m;
        SettingsStore::save(m_cfg);
        emit themeModeChanged();
    }
    setDarkHourMode(computeDarkHour());
}

void ShellController::setDarkHourSchedule(int startHour, int endHour) {
    const int s = (startHour % 24 + 24) % 24;
    const int e = (endHour % 24 + 24) % 24;
    if (m_cfg.darkHourStart != s || m_cfg.darkHourEnd != e) {
        m_cfg.darkHourStart = s;
        m_cfg.darkHourEnd = e;
        SettingsStore::save(m_cfg);
        emit darkHourScheduleChanged();
        if (m_cfg.themeMode == QLatin1String("schedule")) setDarkHourMode(computeDarkHour());
    }
}

void ShellController::setWinKeyHookEnabled(bool enabled) {
    if (m_cfg.replaceWinKey != enabled) { m_cfg.replaceWinKey = enabled; SettingsStore::save(m_cfg); emit winKeyHookChanged(); }
}

void ShellController::setCustomAltTabEnabled(bool enabled) {
    if (m_cfg.customAltTab != enabled) { m_cfg.customAltTab = enabled; SettingsStore::save(m_cfg); emit customAltTabChanged(); }
}

void ShellController::setWipeDurationMs(int ms) {
    const int v = qBound(120, ms, 800);
    if (m_cfg.wipeDurationMs != v) { m_cfg.wipeDurationMs = v; SettingsStore::save(m_cfg); emit wipeDurationMsChanged(); }
}

void ShellController::setSfxEnabled(bool enabled) {
    if (m_cfg.sfxEnabled != enabled) { m_cfg.sfxEnabled = enabled; SettingsStore::save(m_cfg); emit sfxEnabledChanged(); }
}

void ShellController::setHideTaskbarEnabled(bool enabled) {
    if (m_cfg.hideTaskbar != enabled) { m_cfg.hideTaskbar = enabled; SettingsStore::save(m_cfg); emit hideTaskbarChanged(); }
}

void ShellController::setFuukaCalloutsEnabled(bool enabled) {
    if (m_cfg.fuukaCallouts != enabled) { m_cfg.fuukaCallouts = enabled; SettingsStore::save(m_cfg); emit fuukaCalloutsChanged(); }
}

bool ShellController::setHotkey(const QString &action, const QString &combo) {
    if (!m_cfg.hotkeys.contains(action)) return false;
    const QString clean = combo.trimmed();
    if (GlobalHotkeyManager::parseHotkey(clean).second == 0) return false;
    if (m_cfg.hotkeys.value(action) != clean) {
        m_cfg.hotkeys.insert(action, clean);
        SettingsStore::save(m_cfg);
        emit hotkeysChanged();
    }
    return true;
}

void ShellController::resetHotkeys() {
    m_cfg.hotkeys = SettingsStore::defaultHotkeys();
    SettingsStore::save(m_cfg);
    emit hotkeysChanged();
}

void ShellController::toggleDarkHour() {
    setThemeMode(m_darkHourMode ? QStringLiteral("pink") : QStringLiteral("darkhour"));
}

void ShellController::triggerFuukaCallout(const QString &title, const QString &message, const QString &level) {
    if (!m_cfg.fuukaCallouts && level != QLatin1String("critical")) return;
    m_calloutTitle = title;
    m_calloutMessage = message;
    m_calloutLevel = level;
    emit calloutTriggered();
}

void ShellController::requestQuit() { emit quitRequested(); }

void ShellController::handleCommand(const QString &cmd) {
    const QString c = cmd.trimmed().toLower();
    if (c == QLatin1String("quit")) requestQuit();
    else if (c == QLatin1String("dialogue") || c == QLatin1String("hub")) toggleDialogueHub();
    else if (c == QLatin1String("search")) toggleSearchApp();
    else if (c == QLatin1String("calendar")) toggleCalendar();
    else if (c == QLatin1String("audio") || c == QLatin1String("config")) toggleAudioDisplay();
    else if (c == QLatin1String("mail")) toggleMailOverlay();
    else if (c == QLatin1String("taskman")) toggleTaskManager();
    else if (c == QLatin1String("clipboard")) toggleClipboard();
    else if (c == QLatin1String("clock")) toggleClockPeek();
    else if (c == QLatin1String("media")) toggleMediaPeek();
}

void ShellController::evaluateSchedule() {
    if (m_cfg.themeMode == QLatin1String("schedule")) {
        const bool prev = m_darkHourMode;
        const bool nowDh = computeDarkHour();
        if (nowDh != prev) {
            setDarkHourMode(nowDh);
            if (!isFullscreenGame()) {
                triggerFuukaCallout(
                    nowDh ? QStringLiteral("FUUKA · DARK HOUR") : QStringLiteral("FUUKA · MORNING"),
                    nowDh ? QStringLiteral("The Dark Hour has arrived... Stay sharp out there, Kotone!")
                          : QStringLiteral("The Dark Hour is over — good morning, Kotone!"),
                    QStringLiteral("normal"));
            }
        }
    }
    checkBatteryWarnings();
    checkTimeAndScreenTime();
    checkGpuThermalsAsync();
}

void ShellController::checkBatteryWarnings() {
    if (!m_cfg.fuukaCallouts) return;
    SYSTEM_POWER_STATUS sps{};
    if (!GetSystemPowerStatus(&sps) || sps.BatteryLifePercent > 100) return;
    const int pct = static_cast<int>(sps.BatteryLifePercent);
    if (sps.ACLineStatus == 1) {
        m_warnedBat20 = false;
        m_warnedBat10 = false;
        if (pct >= 100 && !m_warnedBatFull) {
            m_warnedBatFull = true;
            if (!isFullscreenGame()) {
                triggerFuukaCallout(QStringLiteral("FUUKA · BATTERY FULL"),
                                    QStringLiteral("Battery's at 100%, Kotone! You can unplug whenever you're ready."),
                                    QStringLiteral("normal"));
            }
        } else if (pct < 96) {
            m_warnedBatFull = false;
        }
        return;
    }
    m_warnedBatFull = false;
    if (pct <= 10 && !m_warnedBat10) {
        m_warnedBat10 = true;
        m_warnedBat20 = true;
        triggerFuukaCallout(QStringLiteral("CRITICAL · BATTERY"),
                            QStringLiteral("Careful, Kotone! Power is critical at %1%! Let's plug in right now!").arg(pct),
                            QStringLiteral("critical"));
    } else if (pct <= 20 && !m_warnedBat20) {
        m_warnedBat20 = true;
        triggerFuukaCallout(QStringLiteral("ALERT · LOW BATTERY"),
                            QStringLiteral("Kotone! Your battery is down to %1% — better find an outlet soon!").arg(pct),
                            QStringLiteral("warn"));
    }
}

void ShellController::checkTimeAndScreenTime() {
    if (!m_cfg.fuukaCallouts) return;
    ++m_sessionMinutes;
    if (m_sessionMinutes > 0 && m_sessionMinutes % 90 == 0 && !isFullscreenGame()) {
        const int hrs = m_sessionMinutes / 60;
        const int mins = m_sessionMinutes % 60;
        const QString span = hrs > 0 ? QStringLiteral("%1h %2m").arg(hrs).arg(mins, 2, 10, QChar('0'))
                                     : QStringLiteral("%1m").arg(mins);
        triggerFuukaCallout(QStringLiteral("FUUKA · BREAK CHECK"),
                            QStringLiteral("You've been at it for %1 straight, Kotone! Stretch your eyes and grab some water!").arg(span),
                            QStringLiteral("normal"));
        return;
    }
    const int hr = QTime::currentTime().hour();
    if (hr != m_lastHourNotified) {
        m_lastHourNotified = hr;
        if (!isFullscreenGame()) {
            const int h12 = (hr % 12 == 0) ? 12 : (hr % 12);
            const QString ampm = hr < 12 ? QStringLiteral("AM") : QStringLiteral("PM");
            if (hr >= 1 && hr <= 4) {
                triggerFuukaCallout(QStringLiteral("FUUKA · LATE NIGHT"),
                                    QStringLiteral("It's already %1:00 %2... Don't push yourself too hard tonight, Kotone!").arg(h12).arg(ampm),
                                    QStringLiteral("warn"));
            } else if (hr == 0) {
                triggerFuukaCallout(QStringLiteral("FUUKA · MIDNIGHT"),
                                    QStringLiteral("It's midnight, Kotone! Another day has rolled over."),
                                    QStringLiteral("normal"));
            }
        }
    }
}

void ShellController::checkGpuThermalsAsync() {
    if (!m_cfg.fuukaCallouts) return;
    std::thread([this]() {
        QProcess proc;
        proc.start(QStringLiteral("nvidia-smi"),
                   {QStringLiteral("--query-gpu=temperature.gpu"),
                    QStringLiteral("--format=csv,noheader,nounits")});
        if (!proc.waitForFinished(1500)) return;
        const QString out = QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
        bool ok = false;
        const int temp = static_cast<int>(std::lround(out.section('\n', 0, 0).trimmed().toDouble(&ok)));
        if (!ok) return;
        const qint64 nowMs = m_clock.elapsed();
        if (temp >= 90 && (nowMs - m_lastGpuCritMs > 240000)) {
            m_lastGpuCritMs = nowMs;
            m_lastGpuWarnMs = nowMs;
            QMetaObject::invokeMethod(this, [this, temp]() {
                triggerFuukaCallout(QStringLiteral("DANGER · OVERHEAT"),
                                    QStringLiteral("GPU hit %1°C! Crank Cooler Boost / Max Fan NOW before it thermal-reboots!").arg(temp),
                                    QStringLiteral("critical"));
            }, Qt::QueuedConnection);
        } else if (temp >= 82 && (nowMs - m_lastGpuWarnMs > 300000)) {
            m_lastGpuWarnMs = nowMs;
            QMetaObject::invokeMethod(this, [this, temp]() {
                triggerFuukaCallout(QStringLiteral("ALERT · GPU TEMP"),
                                    QStringLiteral("Whoa, Kotone! Your RTX 4050 is hitting %1°C — might want to turn up the fan!").arg(temp),
                                    QStringLiteral("warn"));
            }, Qt::QueuedConnection);
        }
    }).detach();
}
