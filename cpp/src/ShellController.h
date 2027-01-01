#pragma once

#include "SettingsStore.h"

#include <QElapsedTimer>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantMap>
#include <functional>

class ShellController : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool searchAppOpen READ searchAppOpen WRITE setSearchAppOpen NOTIFY searchAppOpenChanged)
    Q_PROPERTY(bool searchFromDialogue READ searchFromDialogue NOTIFY searchFromDialogueChanged)
    Q_PROPERTY(QString searchInitialQuery READ searchInitialQuery NOTIFY searchInitialQueryChanged)
    Q_PROPERTY(bool calendarOpen READ calendarOpen WRITE setCalendarOpen NOTIFY calendarOpenChanged)
    Q_PROPERTY(bool monthlyCalendarOpen READ monthlyCalendarOpen NOTIFY monthlyCalendarOpenChanged)
    Q_PROPERTY(bool dialogueHubOpen READ dialogueHubOpen WRITE setDialogueHubOpen NOTIFY dialogueHubOpenChanged)
    Q_PROPERTY(QString dialogueSubMode READ dialogueSubMode NOTIFY dialogueSubModeChanged)
    Q_PROPERTY(bool audioDisplayOpen READ audioDisplayOpen WRITE setAudioDisplayOpen NOTIFY audioDisplayOpenChanged)
    Q_PROPERTY(bool networkPanelOpen READ networkPanelOpen WRITE setNetworkPanelOpen NOTIFY networkPanelOpenChanged)
    Q_PROPERTY(bool mailOverlayOpen READ mailOverlayOpen WRITE setMailOverlayOpen NOTIFY mailOverlayOpenChanged)
    Q_PROPERTY(bool taskManagerOpen READ taskManagerOpen WRITE setTaskManagerOpen NOTIFY taskManagerOpenChanged)
    Q_PROPERTY(bool clipboardOpen READ clipboardOpen WRITE setClipboardOpen NOTIFY clipboardOpenChanged)
    Q_PROPERTY(bool snipOpen READ snipOpen WRITE setSnipOpen NOTIFY snipOpenChanged)
    Q_PROPERTY(bool clockPeekOpen READ clockPeekOpen WRITE setClockPeekOpen NOTIFY clockPeekOpenChanged)
    Q_PROPERTY(bool mediaPeekOpen READ mediaPeekOpen WRITE setMediaPeekOpen NOTIFY mediaPeekOpenChanged)
    Q_PROPERTY(bool mediaBladeHovered READ mediaBladeHovered NOTIFY mediaBladeHoveredChanged)
    Q_PROPERTY(bool deviceDockHovered READ deviceDockHovered NOTIFY deviceDockHoveredChanged)
    Q_PROPERTY(bool windowsDockHovered READ windowsDockHovered NOTIFY windowsDockHoveredChanged)
    Q_PROPERTY(bool darkHourMode READ darkHourMode WRITE setDarkHourMode NOTIFY darkHourModeChanged)
    Q_PROPERTY(QString protagonist READ protagonist NOTIFY protagonistChanged)
    Q_PROPERTY(bool makotoMode READ makotoMode NOTIFY protagonistChanged)
    Q_PROPERTY(QString themeMode READ themeMode NOTIFY themeModeChanged)
    Q_PROPERTY(int darkHourStart READ darkHourStart NOTIFY darkHourScheduleChanged)
    Q_PROPERTY(int darkHourEnd READ darkHourEnd NOTIFY darkHourScheduleChanged)
    Q_PROPERTY(bool winKeyHookEnabled READ winKeyHookEnabled NOTIFY winKeyHookChanged)
    Q_PROPERTY(bool customAltTabEnabled READ customAltTabEnabled NOTIFY customAltTabChanged)
    Q_PROPERTY(int wipeDurationMs READ wipeDurationMs NOTIFY wipeDurationMsChanged)
    Q_PROPERTY(bool sfxEnabled READ sfxEnabled NOTIFY sfxEnabledChanged)
    Q_PROPERTY(bool hideTaskbarEnabled READ hideTaskbarEnabled NOTIFY hideTaskbarChanged)
    Q_PROPERTY(bool fuukaCalloutsEnabled READ fuukaCalloutsEnabled NOTIFY fuukaCalloutsChanged)
    Q_PROPERTY(QString calloutTitle READ calloutTitle NOTIFY calloutTriggered)
    Q_PROPERTY(QString calloutMessage READ calloutMessage NOTIFY calloutTriggered)
    Q_PROPERTY(QString calloutLevel READ calloutLevel NOTIFY calloutTriggered)
    Q_PROPERTY(bool altTabOpen READ altTabOpen NOTIFY altTabOpenChanged)
    Q_PROPERTY(int altTabIndex READ altTabIndex NOTIFY altTabIndexChanged)
    Q_PROPERTY(bool altTabFromBottom READ altTabFromBottom NOTIFY altTabFromBottomChanged)
    Q_PROPERTY(QVariantMap hotkeys READ hotkeys NOTIFY hotkeysChanged)

public:
    explicit ShellController(QObject *parent = nullptr);
    void setFullscreenGuard(std::function<bool()> guard) { m_fullscreenGuard = std::move(guard); }

    bool searchAppOpen() const { return m_searchAppOpen; }
    void setSearchAppOpen(bool val);
    bool searchFromDialogue() const { return m_searchFromDialogue; }
    QString searchInitialQuery() const { return m_searchInitialQuery; }
    bool calendarOpen() const { return m_calendarOpen; }
    void setCalendarOpen(bool val);
    bool monthlyCalendarOpen() const { return m_monthlyCalendarOpen; }
    bool dialogueHubOpen() const { return m_dialogueHubOpen; }
    void setDialogueHubOpen(bool val);
    QString dialogueSubMode() const { return m_dialogueSubMode; }
    bool audioDisplayOpen() const { return m_audioDisplayOpen; }
    void setAudioDisplayOpen(bool val);
    bool networkPanelOpen() const { return m_networkPanelOpen; }
    void setNetworkPanelOpen(bool val);
    bool mailOverlayOpen() const { return m_mailOverlayOpen; }
    void setMailOverlayOpen(bool val);
    bool taskManagerOpen() const { return m_taskManagerOpen; }
    void setTaskManagerOpen(bool val);
    bool clipboardOpen() const { return m_clipboardOpen; }
    void setClipboardOpen(bool val);
    bool snipOpen() const { return m_snipOpen; }
    void setSnipOpen(bool val);
    bool clockPeekOpen() const { return m_clockPeekOpen; }
    void setClockPeekOpen(bool val);
    bool mediaPeekOpen() const { return m_mediaPeekOpen; }
    void setMediaPeekOpen(bool val);
    bool mediaBladeHovered() const { return m_mediaBladeHovered; }
    bool deviceDockHovered() const { return m_deviceDockHovered; }
    bool windowsDockHovered() const { return m_windowsDockHovered; }
    bool darkHourMode() const { return m_darkHourMode; }
    void setDarkHourMode(bool val);
    QString protagonist() const { return QStringLiteral("kotone"); }
    bool makotoMode() const { return false; }
    QString themeMode() const { return m_cfg.themeMode; }
    int darkHourStart() const { return m_cfg.darkHourStart; }
    int darkHourEnd() const { return m_cfg.darkHourEnd; }
    bool winKeyHookEnabled() const { return m_cfg.replaceWinKey; }
    bool customAltTabEnabled() const { return m_cfg.customAltTab; }
    int wipeDurationMs() const { return m_cfg.wipeDurationMs; }
    bool sfxEnabled() const { return m_cfg.sfxEnabled; }
    bool hideTaskbarEnabled() const { return m_cfg.hideTaskbar; }
    bool fuukaCalloutsEnabled() const { return m_cfg.fuukaCallouts; }
    QString calloutTitle() const { return m_calloutTitle; }
    QString calloutMessage() const { return m_calloutMessage; }
    QString calloutLevel() const { return m_calloutLevel; }
    bool altTabOpen() const { return m_altTabOpen; }
    int altTabIndex() const { return m_altTabIndex; }
    bool altTabFromBottom() const { return m_altTabFromBottom; }
    QVariantMap hotkeys() const;

    // QML Slots
    Q_INVOKABLE void clearSearchInitialQuery();
    Q_INVOKABLE void closeSearchAppLaunched();
    Q_INVOKABLE void openSearchWithQuery(const QString &query);
    Q_INVOKABLE void openSearchFromDialogue(const QString &query);
    Q_INVOKABLE void openAudioDisplayFromDialogue();
    Q_INVOKABLE void openNetworkFromDialogue();
    Q_INVOKABLE void openCalendarFromDialogue();
    Q_INVOKABLE void openMailFromDialogue();
    Q_INVOKABLE void openTaskManagerFromDialogue();
    Q_INVOKABLE void openClipboardFromDialogue();
    Q_INVOKABLE void onModalClosedCompletely();
    Q_INVOKABLE void notifyDialogueActivated();

    Q_INVOKABLE void toggleSearchApp();
    Q_INVOKABLE void openSearchApp();
    Q_INVOKABLE void closeSearchApp();
    Q_INVOKABLE void toggleCalendar();
    Q_INVOKABLE void openCalendar();
    Q_INVOKABLE void closeCalendar();
    Q_INVOKABLE void openMonthlyCalendarFromCalendar();
    Q_INVOKABLE void closeMonthlyCalendar();
    Q_INVOKABLE void toggleDialogueHub();
    Q_INVOKABLE void openDialogueHub();
    Q_INVOKABLE void closeDialogueHub();
    Q_INVOKABLE void toggleAudioDisplay();
    Q_INVOKABLE void openAudioDisplay();
    Q_INVOKABLE void closeAudioDisplay();
    Q_INVOKABLE void closeNetworkPanel();
    Q_INVOKABLE void openMailOverlay();
    Q_INVOKABLE void closeMailOverlay();
    Q_INVOKABLE void toggleMailOverlay();
    Q_INVOKABLE void openTaskManager();
    Q_INVOKABLE void closeTaskManager();
    Q_INVOKABLE void toggleTaskManager();
    Q_INVOKABLE void closeClipboard();
    Q_INVOKABLE void toggleClipboard();
    Q_INVOKABLE void openSnip();
    Q_INVOKABLE void closeSnip();
    Q_INVOKABLE void toggleClockPeek();
    Q_INVOKABLE void closeClockPeek();
    Q_INVOKABLE void toggleMediaPeek();
    Q_INVOKABLE void closeMediaPeek();
    Q_INVOKABLE void setMediaBladeHovered(bool hovered);
    Q_INVOKABLE void setDeviceDockHovered(bool hovered);
    Q_INVOKABLE void setWindowsDockHovered(bool hovered);

    Q_INVOKABLE void setAltTabIndex(int idx);
    Q_INVOKABLE void stepAltTab(int delta, int count);
    Q_INVOKABLE void toggleAltTabOverview(int count);
    Q_INVOKABLE void requestAltTabCommit();
    Q_INVOKABLE void openAltTabFromBottom();
    Q_INVOKABLE void closeAltTab();

    Q_INVOKABLE void setProtagonist(const QString &protag);
    Q_INVOKABLE void toggleProtagonist();
    Q_INVOKABLE void setThemeMode(const QString &mode);
    Q_INVOKABLE void setDarkHourSchedule(int startHour, int endHour);
    Q_INVOKABLE void setWinKeyHookEnabled(bool enabled);
    Q_INVOKABLE void setCustomAltTabEnabled(bool enabled);
    Q_INVOKABLE void setWipeDurationMs(int ms);
    Q_INVOKABLE void setSfxEnabled(bool enabled);
    Q_INVOKABLE void setHideTaskbarEnabled(bool enabled);
    Q_INVOKABLE void setFuukaCalloutsEnabled(bool enabled);
    Q_INVOKABLE bool setHotkey(const QString &action, const QString &combo);
    Q_INVOKABLE void resetHotkeys();
    Q_INVOKABLE void toggleDarkHour();
    Q_INVOKABLE void triggerFuukaCallout(const QString &title, const QString &message, const QString &level = QStringLiteral("normal"));
    Q_INVOKABLE void requestQuit();
    Q_INVOKABLE void handleCommand(const QString &cmd);

signals:
    void searchAppOpenChanged();
    void searchFromDialogueChanged();
    void searchInitialQueryChanged();
    void calendarOpenChanged();
    void monthlyCalendarOpenChanged();
    void dialogueHubOpenChanged();
    void dialogueSubModeChanged();
    void audioDisplayOpenChanged();
    void networkPanelOpenChanged();
    void mailOverlayOpenChanged();
    void taskManagerOpenChanged();
    void clipboardOpenChanged();
    void snipOpenChanged();
    void clockPeekOpenChanged();
    void mediaPeekOpenChanged();
    void mediaBladeHoveredChanged();
    void deviceDockHoveredChanged();
    void windowsDockHoveredChanged();
    void dialogueActivated();
    void darkHourModeChanged();
    void protagonistChanged();
    void themeModeChanged();
    void darkHourScheduleChanged();
    void winKeyHookChanged();
    void customAltTabChanged();
    void wipeDurationMsChanged();
    void sfxEnabledChanged();
    void hideTaskbarChanged();
    void fuukaCalloutsChanged();
    void calloutTriggered();
    void altTabOpenChanged();
    void altTabIndexChanged();
    void altTabFromBottomChanged();
    void altTabCommitRequested();
    void hotkeysChanged();
    void osdPreviewRequested(const QString &kind, int value, bool muted);
    void quitRequested();

private:
    bool computeDarkHour() const;
    bool isFullscreenGame() const;
    void setDialogueSubMode(const QString &mode);
    void closeAllModals(const QString &exceptName = QString());
    void evaluateSchedule();
    void checkBatteryWarnings();
    void checkTimeAndScreenTime();
    void checkGpuThermalsAsync();

    ShellSettings m_cfg;
    bool m_searchAppOpen = false;
    bool m_searchFromDialogue = false;
    QString m_searchInitialQuery;
    bool m_calendarOpen = false;
    bool m_monthlyCalendarOpen = false;
    bool m_dialogueHubOpen = false;
    QString m_dialogueSubMode;
    bool m_audioDisplayOpen = false;
    bool m_networkPanelOpen = false;
    bool m_mailOverlayOpen = false;
    bool m_taskManagerOpen = false;
    bool m_clipboardOpen = false;
    bool m_snipOpen = false;
    bool m_clockPeekOpen = false;
    bool m_mediaPeekOpen = false;
    bool m_mediaBladeHovered = false;
    bool m_deviceDockHovered = false;
    bool m_windowsDockHovered = false;
    bool m_darkHourMode = false;
    bool m_altTabOpen = false;
    int m_altTabIndex = 0;
    bool m_altTabFromBottom = false;
    bool m_returnToDialogue = false;

    QString m_calloutTitle = QStringLiteral("FUUKA · NAVIGATOR");
    QString m_calloutMessage;
    QString m_calloutLevel = QStringLiteral("normal");
    bool m_warnedBat20 = false;
    bool m_warnedBat10 = false;
    bool m_warnedBatFull = false;
    qint64 m_lastGpuWarnMs = -999999;
    qint64 m_lastGpuCritMs = -999999;
    int m_sessionMinutes = 0;
    int m_lastHourNotified = -1;
    QElapsedTimer m_clock;
    QTimer m_scheduleTimer;
    std::function<bool()> m_fullscreenGuard;
};
