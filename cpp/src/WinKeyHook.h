#pragma once

#include <QObject>
#include <atomic>
#include <thread>
#include <windows.h>

class SoloWinKeyHook : public QObject {
    Q_OBJECT
public:
    explicit SoloWinKeyHook(QObject *parent = nullptr);
    ~SoloWinKeyHook() override;

    void configure(bool winEnabled, bool altTabEnabled);
    void start();
    void stop();

signals:
    void soloWinPressed();
    void winTabPressed();
    void altTabStep(int delta);
    void altTabCommit();
    void altTabCancel();
    void snipRequested();
    void volumeKeyPressed(int deltaStep, bool toggleMute);

private:
    static LRESULT CALLBACK hookProc(int nCode, WPARAM wParam, LPARAM lParam);
    void runLoop();

    static SoloWinKeyHook *s_instance;
    std::atomic<bool> m_winEnabled{false};
    std::atomic<bool> m_altTabEnabled{false};
    std::atomic<DWORD> m_threadId{0};
    bool m_winDown = false;
    bool m_otherPressed = false;
    bool m_altTabActive = false;
    bool m_swallowTabUp = false;
    ULONGLONG m_lastComboTick = 0;
    std::thread m_thread;
};
