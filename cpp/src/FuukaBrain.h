#pragma once

#include <QElapsedTimer>
#include <QJsonArray>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QObject>
#include <QProcess>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <functional>

class QNetworkReply;
class SfxManager;

class FuukaBrain : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool serverRunning READ serverRunning NOTIFY serverRunningChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY statusTextChanged)
    Q_PROPERTY(QString lastResult READ lastResult NOTIFY lastResultChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)
    Q_PROPERTY(QString lastMode READ lastMode NOTIFY lastModeChanged)
    Q_PROPERTY(QString provider READ provider WRITE setProvider NOTIFY providerChanged)
    Q_PROPERTY(bool hasNanoGptKey READ hasNanoGptKey NOTIFY providerChanged)
    Q_PROPERTY(QString dialogueLine READ dialogueLine NOTIFY dialogueUpdated)
    Q_PROPERTY(QString dialogueMood READ dialogueMood NOTIFY dialogueUpdated)
    Q_PROPERTY(QVariantList dialogueChoices READ dialogueChoices NOTIFY dialogueUpdated)
    Q_PROPERTY(bool dialogueActive READ dialogueActive NOTIFY dialogueUpdated)
    Q_PROPERTY(QString vibe READ vibe WRITE setVibe NOTIFY vibeChanged)
    Q_PROPERTY(QString customPrompt READ customPrompt WRITE setCustomPrompt NOTIFY customPromptChanged)
    Q_PROPERTY(bool voiceEnabled READ voiceEnabled WRITE setVoiceEnabled NOTIFY voiceEnabledChanged)

public:
    explicit FuukaBrain(QObject *parent = nullptr);
    ~FuukaBrain() override;

    void setFullscreenGuard(std::function<bool()> guard);
    void setSfxManager(SfxManager *sfx);

    bool busy() const { return m_busy; }
    bool serverRunning() const { return m_serverRunning; }
    QString statusText() const { return m_statusText; }
    QString lastResult() const { return m_lastResult; }
    QString lastError() const { return m_lastError; }
    QString lastMode() const { return m_lastMode; }
    QString provider() const { return m_provider; }
    bool hasNanoGptKey() const { return !m_nanoGptKey.isEmpty(); }
    QString dialogueLine() const { return m_dialogueLine; }
    QString dialogueMood() const { return m_dialogueMood; }
    QVariantList dialogueChoices() const { return m_dialogueChoices; }
    bool dialogueActive() const { return m_dialogueActive; }
    QString vibe() const { return m_vibe; }
    QString customPrompt() const { return m_customPrompt; }
    bool voiceEnabled() const { return m_voiceEnabled; }

    void setProvider(const QString &provider);
    void setVibe(const QString &vibe);
    void setCustomPrompt(const QString &prompt);
    void setVoiceEnabled(bool enabled);

    Q_INVOKABLE void scanImage(const QString &base64Png, const QString &mode);
    Q_INVOKABLE void askFuuka(const QString &prompt, const QString &systemOverride = QString());
    Q_INVOKABLE void startSocialLink(const QString &contextHint = QString());
    Q_INVOKABLE void pickChoice(int index);
    Q_INVOKABLE void sendFreeReply(const QString &text);
    Q_INVOKABLE void resetDialogue();
    Q_INVOKABLE void toggleVibe();
    Q_INVOKABLE void toggleProvider();
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void copyLastResult();
    Q_INVOKABLE void stopServer();

signals:
    void busyChanged();
    void serverRunningChanged();
    void statusTextChanged();
    void lastResultChanged();
    void lastErrorChanged();
    void lastModeChanged();
    void providerChanged();
    void scanFinished(const QString &result);
    void scanFailed(const QString &error);
    void dialogueUpdated();
    void dialogueActionRequested(const QString &action);
    void vibeChanged();
    void customPromptChanged();
    void voiceEnabledChanged();

private:
    void reloadSecrets();
    QString aiBaseDir() const;
    void setBusy(bool b);
    void setServerRunning(bool r);
    void setStatusText(const QString &text);
    void setLastResult(const QString &res);
    void setLastError(const QString &err);
    void setLastMode(const QString &mode);

    void dispatchRequest(const QJsonObject &payload, bool isVision, bool isDialogue = false);
    void ensureLocalServerAndSend();
    void startLocalServer();
    void pollLocalHealth();
    void sendHttpRequest(const QJsonObject &payload, bool useCloud, bool isDialogue);
    void onChatReplyFinished(QNetworkReply *reply, quint64 reqId, bool useCloud, bool isDialogue);
    void failRequest(const QString &err);

    QString buildDialogueSystemPrompt() const;
    void trimDialogueHistory();
    void sendDialogueTurn();
    void parseAndApplyDialogueResponse(const QString &raw);
    void playVoiceForMood(const QString &mood, bool isOpeningTurn);

    QNetworkAccessManager m_nam;
    QProcess *m_serverProc = nullptr;
    QNetworkReply *m_activeReply = nullptr;
    QNetworkReply *m_healthReply = nullptr;
    SfxManager *m_sfx = nullptr;

    QTimer m_healthTimer;
    QTimer m_idleTimer;
    QTimer m_gameGuardTimer;
    QElapsedTimer m_bootElapsed;

    std::function<bool()> m_fullscreenGuard;

    bool m_busy = false;
    bool m_serverRunning = false;
    bool m_hasPendingLocal = false;
    bool m_pendingIsVision = false;
    bool m_pendingIsDialogue = false;
    bool m_activeIsDialogue = false;
    quint64 m_requestSeq = 0;

    QJsonObject m_pendingPayload;
    QJsonArray m_dialogueHistory;

    QString m_statusText;
    QString m_lastResult;
    QString m_lastError;
    QString m_lastMode;
    QString m_provider = QStringLiteral("local");

    QString m_dialogueLine;
    QString m_dialogueMood = QStringLiteral("happy");
    QVariantList m_dialogueChoices;
    bool m_dialogueActive = false;
    QString m_vibe = QStringLiteral("navigator");
    QString m_customPrompt;
    bool m_voiceEnabled = true;

    QString m_nanoGptKey;
    QString m_nanoGptVisionModel = QStringLiteral("qwen/qwen2.5-vl-72b-instruct");
    QString m_nanoGptTextModel = QStringLiteral("deepseek-chat");
};
