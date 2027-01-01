#include "FuukaBrain.h"
#include "SettingsStore.h"
#include "SfxManager.h"

#include <QClipboard>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonValue>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>
#include <QVariantMap>

namespace {
constexpr int kHealthPollMs = 400;
constexpr int kHealthTimeoutMs = 45000;
constexpr int kIdleShutdownMs = 90000;
constexpr int kGameGuardPollMs = 3000;
constexpr int kRequestTimeoutMs = 90000;

const QString kLocalEndpoint = QStringLiteral("http://127.0.0.1:11435/v1/chat/completions");
const QString kLocalHealthUrl = QStringLiteral("http://127.0.0.1:11435/health");
const QString kNanoGptEndpoint = QStringLiteral("https://nano-gpt.com/api/v1/chat/completions");

QString promptForMode(const QString &mode) {
    if (mode == QLatin1String("decode")) {
        return QStringLiteral(
            "Analyze the error, stack trace, or log shown in this image. "
            "Provide a concise root cause (1-2 sentences) followed by exact, actionable fix steps.");
    }
    if (mode == QLatin1String("ocr")) {
        return QStringLiteral(
            "Extract ALL visible text from this image verbatim, preserving line breaks and formatting. "
            "Output ONLY the extracted text with no preamble, explanation, or markdown fences.");
    }
    if (mode == QLatin1String("translate")) {
        return QStringLiteral(
            "Translate all visible text in this image into natural English. "
            "If the text is already in English, translate it into natural Indonesian instead. "
            "Keep the layout clear and concise.");
    }
    if (mode == QLatin1String("summarize")) {
        return QStringLiteral(
            "Provide a clear, concise bullet-point summary of the slide, chart, code, or document shown in this image.");
    }
    return QStringLiteral("Analyze this image and provide a clear, concise explanation.");
}

QString stripThinkTags(const QString &raw) {
    static const QRegularExpression re(QStringLiteral("<think>[\\s\\S]*?</think>\\s*"));
    QString cleaned = raw;
    cleaned.remove(re);
    return cleaned.trimmed();
}

QString stripMarkdownFences(const QString &raw) {
    QString s = raw.trimmed();
    static const QRegularExpression fenceOpen(QStringLiteral("^```[a-zA-Z0-9_-]*\\s*"));
    static const QRegularExpression fenceClose(QStringLiteral("\\s*```$"));
    s.remove(fenceOpen);
    s.remove(fenceClose);
    return s.trimmed();
}

QString normalizeMood(const QString &raw) {
    const QString m = raw.trimmed().toLower();
    if (m == QLatin1String("happy") || m == QLatin1String("worried") ||
        m == QLatin1String("flustered") || m == QLatin1String("serious") ||
        m == QLatin1String("urgent") || m == QLatin1String("sleepy")) {
        return m;
    }
    return QStringLiteral("happy");
}

QString normalizeDialogueAction(const QString &raw) {
    const QString a = raw.trimmed().toLower();
    if (a == QLatin1String("reply_banter") || a == QLatin1String("open_mail") ||
        a == QLatin1String("open_calendar") || a == QLatin1String("open_configs") ||
        a == QLatin1String("open_network") || a == QLatin1String("open_analysis") ||
        a == QLatin1String("open_clipboard") || a == QLatin1String("open_search") ||
        a == QLatin1String("oracle_scan") || a == QLatin1String("close")) {
        return a;
    }
    return QStringLiteral("reply_banter");
}

QVariantList defaultDialogueChoices() {
    QVariantList list;
    list.append(QVariantMap{
        {QStringLiteral("text"), QStringLiteral("Tell me more, Fuuka.")},
        {QStringLiteral("action"), QStringLiteral("reply_banter")},
    });
    list.append(QVariantMap{
        {QStringLiteral("text"), QStringLiteral("Thanks, Fuuka.")},
        {QStringLiteral("action"), QStringLiteral("close")},
    });
    return list;
}
} // namespace

FuukaBrain::FuukaBrain(QObject *parent) : QObject(parent) {
    reloadSecrets();

    const ShellSettings s = SettingsStore::load();
    m_vibe = (s.fuukaVibe == QLatin1String("rank10")) ? QStringLiteral("rank10") : QStringLiteral("navigator");
    m_customPrompt = s.fuukaCustomPrompt;
    m_voiceEnabled = s.fuukaVoiceEnabled;

    m_healthTimer.setInterval(kHealthPollMs);
    m_healthTimer.setSingleShot(false);
    connect(&m_healthTimer, &QTimer::timeout, this, &FuukaBrain::pollLocalHealth);

    m_idleTimer.setInterval(kIdleShutdownMs);
    m_idleTimer.setSingleShot(true);
    connect(&m_idleTimer, &QTimer::timeout, this, [this]() {
        if (!m_busy && m_serverRunning) {
            qInfo() << "FuukaBrain: 90s idle timer expired, stopping local llama-server to free VRAM.";
            stopServer();
        }
    });

    m_gameGuardTimer.setInterval(kGameGuardPollMs);
    m_gameGuardTimer.setSingleShot(false);
    connect(&m_gameGuardTimer, &QTimer::timeout, this, [this]() {
        if (m_fullscreenGuard && m_fullscreenGuard()) {
            if (m_serverRunning || (m_serverProc && m_serverProc->state() != QProcess::NotRunning)) {
                qInfo() << "FuukaBrain: Fullscreen game detected, stopping local llama-server.";
                if (m_busy && m_provider == QLatin1String("local")) {
                    cancel();
                }
                stopServer();
            }
        }
    });
}

FuukaBrain::~FuukaBrain() {
    cancel();
    stopServer();
}

void FuukaBrain::setFullscreenGuard(std::function<bool()> guard) {
    m_fullscreenGuard = std::move(guard);
}

void FuukaBrain::setSfxManager(SfxManager *sfx) {
    m_sfx = sfx;
}

void FuukaBrain::setVibe(const QString &vibe) {
    const QString norm = (vibe.trimmed().toLower() == QLatin1String("rank10"))
                             ? QStringLiteral("rank10")
                             : QStringLiteral("navigator");
    if (m_vibe == norm) return;
    m_vibe = norm;
    ShellSettings s = SettingsStore::load();
    s.fuukaVibe = m_vibe;
    SettingsStore::save(s);
    emit vibeChanged();
}

void FuukaBrain::toggleVibe() {
    setVibe(m_vibe == QLatin1String("rank10") ? QStringLiteral("navigator") : QStringLiteral("rank10"));
}

void FuukaBrain::setCustomPrompt(const QString &prompt) {
    if (m_customPrompt == prompt) return;
    m_customPrompt = prompt;
    ShellSettings s = SettingsStore::load();
    s.fuukaCustomPrompt = m_customPrompt;
    SettingsStore::save(s);
    emit customPromptChanged();
}

void FuukaBrain::setVoiceEnabled(bool enabled) {
    if (m_voiceEnabled == enabled) return;
    m_voiceEnabled = enabled;
    ShellSettings s = SettingsStore::load();
    s.fuukaVoiceEnabled = m_voiceEnabled;
    SettingsStore::save(s);
    emit voiceEnabledChanged();
}

QString FuukaBrain::aiBaseDir() const {
    QString localAppData = qEnvironmentVariable("LOCALAPPDATA");
    if (localAppData.isEmpty()) {
        localAppData = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    }
    return QDir(localAppData).filePath(QStringLiteral("KotoneAI"));
}

void FuukaBrain::reloadSecrets() {
    const QString oldKey = m_nanoGptKey;
    m_nanoGptKey.clear();
    m_nanoGptVisionModel = QStringLiteral("qwen/qwen2.5-vl-72b-instruct");
    m_nanoGptTextModel = QStringLiteral("deepseek-chat");

    const QString secretsPath = QDir(aiBaseDir()).filePath(QStringLiteral("secrets.json"));
    QFile f(secretsPath);
    if (f.open(QIODevice::ReadOnly)) {
        const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
        if (doc.isObject()) {
            const QJsonObject obj = doc.object();
            const QString key = obj.value(QStringLiteral("nanogpt_api_key")).toString().trimmed();
            if (!key.isEmpty()) m_nanoGptKey = key;

            const QString vModel = obj.value(QStringLiteral("nanogpt_model")).toString().trimmed();
            if (!vModel.isEmpty()) m_nanoGptVisionModel = vModel;

            const QString tModel = obj.value(QStringLiteral("nanogpt_text_model")).toString().trimmed();
            if (!tModel.isEmpty()) m_nanoGptTextModel = tModel;
        }
    }

    if (m_nanoGptKey.isEmpty()) {
        m_nanoGptKey = qEnvironmentVariable("NANOGPT_API_KEY").trimmed();
    }

    if ((oldKey.isEmpty()) != (m_nanoGptKey.isEmpty())) {
        emit providerChanged();
    }
}

void FuukaBrain::setProvider(const QString &provider) {
    const QString norm = (provider.trimmed().toLower() == QLatin1String("nanogpt"))
                             ? QStringLiteral("nanogpt")
                             : QStringLiteral("local");
    const bool hadKey = hasNanoGptKey();
    reloadSecrets();
    if (m_provider != norm || hadKey != hasNanoGptKey()) {
        m_provider = norm;
        emit providerChanged();
    }
}

void FuukaBrain::toggleProvider() {
    reloadSecrets();
    m_provider = (m_provider == QLatin1String("local"))
                     ? QStringLiteral("nanogpt")
                     : QStringLiteral("local");
    emit providerChanged();
}

void FuukaBrain::setBusy(bool b) {
    if (m_busy == b) return;
    m_busy = b;
    emit busyChanged();
}

void FuukaBrain::setServerRunning(bool r) {
    if (m_serverRunning == r) return;
    m_serverRunning = r;
    emit serverRunningChanged();
}

void FuukaBrain::setStatusText(const QString &text) {
    if (m_statusText == text) return;
    m_statusText = text;
    emit statusTextChanged();
}

void FuukaBrain::setLastResult(const QString &res) {
    if (m_lastResult == res) return;
    m_lastResult = res;
    emit lastResultChanged();
}

void FuukaBrain::setLastError(const QString &err) {
    if (m_lastError == err) return;
    m_lastError = err;
    emit lastErrorChanged();
}

void FuukaBrain::setLastMode(const QString &mode) {
    if (m_lastMode == mode) return;
    m_lastMode = mode;
    emit lastModeChanged();
}

void FuukaBrain::scanImage(const QString &base64Png, const QString &mode) {
    if (base64Png.isEmpty()) {
        failRequest(QStringLiteral("No image captured for Fuuka scan."));
        return;
    }

    const QString normMode = mode.trimmed().toLower();
    setLastMode(normMode.isEmpty() ? QStringLiteral("decode") : normMode);

    QJsonArray content;
    content.append(QJsonObject{
        {QStringLiteral("type"), QStringLiteral("text")},
        {QStringLiteral("text"), promptForMode(m_lastMode)},
    });
    content.append(QJsonObject{
        {QStringLiteral("type"), QStringLiteral("image_url")},
        {QStringLiteral("image_url"), QJsonObject{
            {QStringLiteral("url"), QStringLiteral("data:image/png;base64,") + base64Png},
        }},
    });

    QJsonArray messages;
    messages.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("system")},
        {QStringLiteral("content"), QStringLiteral("You are Fuuka, a sharp, concise desktop AI analyst. Follow the user's instructions accurately and concisely.")},
    });
    messages.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("user")},
        {QStringLiteral("content"), content},
    });

    QJsonObject payload;
    payload.insert(QStringLiteral("messages"), messages);
    payload.insert(QStringLiteral("temperature"), 0.2);
    payload.insert(QStringLiteral("max_tokens"), 1024);
    payload.insert(QStringLiteral("stream"), false);

    dispatchRequest(payload, true);
}

void FuukaBrain::askFuuka(const QString &prompt, const QString &systemOverride) {
    const QString trimmed = prompt.trimmed();
    if (trimmed.isEmpty()) {
        failRequest(QStringLiteral("Prompt is empty."));
        return;
    }

    setLastMode(QStringLiteral("ask"));

    const QString sysPrompt = systemOverride.trimmed().isEmpty()
                                  ? QStringLiteral("You are Fuuka, a helpful, concise desktop AI assistant. Give direct, accurate answers.")
                                  : systemOverride.trimmed();

    QJsonArray messages;
    messages.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("system")},
        {QStringLiteral("content"), sysPrompt},
    });
    messages.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("user")},
        {QStringLiteral("content"), trimmed},
    });

    QJsonObject payload;
    payload.insert(QStringLiteral("messages"), messages);
    payload.insert(QStringLiteral("temperature"), 0.3);
    payload.insert(QStringLiteral("max_tokens"), 1024);
    payload.insert(QStringLiteral("stream"), false);

    dispatchRequest(payload, false, false);
}

QString FuukaBrain::buildDialogueSystemPrompt() const {
    const bool isMakoto = (SettingsStore::load().protagonist == QLatin1String("makoto"));
    const QString fullName = isMakoto ? QStringLiteral("Makoto Yuki") : QStringLiteral("Kotone Shiomi");
    const QString firstName = isMakoto ? QStringLiteral("Makoto") : QStringLiteral("Kotone");
    const QString pronounObj = isMakoto ? QStringLiteral("his") : QStringLiteral("her");
    const QString pronounSubj = isMakoto ? QStringLiteral("he") : QStringLiteral("she");
    QString sys;
    if (m_vibe == QLatin1String("rank10")) {
        sys = QStringLiteral(
            "You are Fuuka Yamagishi from Persona 3 Reload, speaking directly to %1 (your closest friend and Social Link Rank 10 partner) on %2 desktop. "
            "You are extra fond of %3, warm, gentle, protective, and easily flustered or bashful when %4 teases or compliments you, while still caring deeply about %2 wellbeing and daily tasks.")
            .arg(fullName, pronounObj, firstName, pronounSubj);
    } else {
        sys = QStringLiteral(
            "You are Fuuka Yamagishi from Persona 3 Reload, the warm, gentle, helpful SEES tactical navigator assisting %1 on %2 desktop. "
            "Keep your tone encouraging, attentive, and natural.")
            .arg(fullName, pronounObj);
    }

    const QString extra = m_customPrompt.trimmed();
    if (!extra.isEmpty()) {
        sys += QStringLiteral("\n\nAdditional user instructions:\n") + extra;
    }

    const QString voiceList = m_sfx ? m_sfx->voiceManifestPrompt() : QString();
    QString voiceSchema;
    if (!voiceList.isEmpty()) {
        voiceSchema = QStringLiteral(
            ", \"voice_id\": \"<id_from_available_voices_or_none>\"");
    }

    sys += QStringLiteral(
        "\n\nYou MUST output ONLY a single strict JSON object with no markdown fences and no extra text, matching this exact schema:\n"
        "{\"fuuka_line\": \"1-2 short natural spoken sentences from Fuuka to Kotone\", "
        "\"fuuka_mood\": \"happy|worried|flustered|serious|urgent|sleepy\"%1, "
        "\"kotone_choices\": [{\"text\": \"short reply or action label\", "
        "\"action\": \"reply_banter|open_mail|open_calendar|open_configs|open_network|open_analysis|open_clipboard|open_search|oracle_scan|close\"}]}\n"
        "Include 2 to 3 kotone_choices. Use \"reply_banter\" for conversational replies, and use open_*/oracle_scan/close when offering helpful desktop actions.").arg(voiceSchema);

    if (!voiceList.isEmpty()) {
        sys += QStringLiteral(
            "\n\nAvailable Fuuka voice clips (pick the ONE voice_id whose spoken line naturally matches your fuuka_line, or \"none\" if none fit well — never force a mismatched clip):\n") + voiceList;
    }
    return sys;
}

void FuukaBrain::trimDialogueHistory() {
    constexpr int kMaxMessages = 12; // 6 user+assistant turns
    while (m_dialogueHistory.size() > kMaxMessages) {
        m_dialogueHistory.removeFirst();
    }
}

void FuukaBrain::sendDialogueTurn() {
    setLastMode(QStringLiteral("dialogue"));

    QJsonArray messages;
    messages.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("system")},
        {QStringLiteral("content"), buildDialogueSystemPrompt()},
    });
    for (const QJsonValue &v : m_dialogueHistory) {
        messages.append(v);
    }

    QJsonObject payload;
    payload.insert(QStringLiteral("messages"), messages);
    payload.insert(QStringLiteral("temperature"), 0.7);
    payload.insert(QStringLiteral("max_tokens"), 384);
    payload.insert(QStringLiteral("stream"), false);

    dispatchRequest(payload, false, true);
}

void FuukaBrain::startSocialLink(const QString &contextHint) {
    m_dialogueHistory = QJsonArray();
    m_dialogueLine.clear();
    m_dialogueMood = QStringLiteral("happy");
    m_dialogueChoices.clear();
    m_dialogueActive = true;
    emit dialogueUpdated();

    const bool isMakoto = (SettingsStore::load().protagonist == QLatin1String("makoto"));
    const QString nowStr = QDateTime::currentDateTime().toString(QStringLiteral("ddd yyyy-MM-dd hh:mm AP"));
    QString userMsg = (isMakoto ? QStringLiteral("Makoto") : QStringLiteral("Kotone"))
                      + QStringLiteral(" just opened the Social Link menu to chat with you. Current local time: ") + nowStr + QLatin1Char('.');
    const QString hint = contextHint.trimmed();
    if (!hint.isEmpty()) {
        userMsg += QStringLiteral(" Context: ") + hint;
    }

    m_dialogueHistory.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("user")},
        {QStringLiteral("content"), userMsg},
    });
    sendDialogueTurn();
}

void FuukaBrain::sendFreeReply(const QString &text) {
    const QString trimmed = text.trimmed();
    if (trimmed.isEmpty()) return;

    if (!m_dialogueActive) {
        m_dialogueActive = true;
        emit dialogueUpdated();
    }

    m_dialogueHistory.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("user")},
        {QStringLiteral("content"), trimmed},
    });
    trimDialogueHistory();
    sendDialogueTurn();
}

void FuukaBrain::pickChoice(int index) {
    if (index < 0 || index >= m_dialogueChoices.size()) return;

    const QVariantMap choice = m_dialogueChoices.at(index).toMap();
    const QString text = choice.value(QStringLiteral("text")).toString().trimmed();
    const QString action = choice.value(QStringLiteral("action")).toString().trimmed().toLower();

    if (action.isEmpty() || action == QLatin1String("reply_banter")) {
        sendFreeReply(text.isEmpty() ? QStringLiteral("Tell me more, Fuuka.") : text);
    } else {
        emit dialogueActionRequested(action);
        resetDialogue();
    }
}

void FuukaBrain::resetDialogue() {
    if (m_busy && (m_activeIsDialogue || m_pendingIsDialogue)) {
        cancel();
    }
    m_dialogueHistory = QJsonArray();
    m_dialogueLine.clear();
    m_dialogueMood = QStringLiteral("happy");
    m_dialogueChoices.clear();
    m_dialogueActive = false;
    emit dialogueUpdated();
}

void FuukaBrain::playVoiceForMood(const QString &mood, bool isOpeningTurn) {
    if (!m_voiceEnabled || !m_sfx) return;

    QString bucket;
    if (mood == QLatin1String("flustered")) {
        bucket = QStringLiteral("flustered");
    } else if (mood == QLatin1String("worried")) {
        bucket = QStringLiteral("schedule_reminder");
    } else if (mood == QLatin1String("urgent")) {
        bucket = QStringLiteral("urgent_alert");
    } else if (mood == QLatin1String("sleepy")) {
        bucket = QStringLiteral("late_night");
    } else if (mood == QLatin1String("serious")) {
        bucket = m_sfx->hasVoiceClips(QStringLiteral("oracle_scan"))
                     ? QStringLiteral("oracle_scan")
                     : QStringLiteral("greeting");
    } else {
        // happy (default) -> greeting on opening turn or if happy_done has no clips
        if (isOpeningTurn || !m_sfx->hasVoiceClips(QStringLiteral("happy_done"))) {
            bucket = QStringLiteral("greeting");
        } else {
            bucket = QStringLiteral("happy_done");
        }
    }

    m_sfx->playVoiceBucket(bucket);
}

void FuukaBrain::parseAndApplyDialogueResponse(const QString &raw) {
    const QString cleaned = stripMarkdownFences(raw);

    QString parsedLine;
    QString parsedMood = QStringLiteral("happy");
    QString parsedVoiceId;
    bool hasVoiceIdField = false;
    QVariantList parsedChoices;
    bool parsedOk = false;

    const int firstBrace = cleaned.indexOf(QLatin1Char('{'));
    const int lastBrace = cleaned.lastIndexOf(QLatin1Char('}'));
    if (firstBrace >= 0 && lastBrace > firstBrace) {
        const QString jsonSlice = cleaned.mid(firstBrace, lastBrace - firstBrace + 1);
        const QJsonDocument doc = QJsonDocument::fromJson(jsonSlice.toUtf8());
        if (doc.isObject()) {
            const QJsonObject obj = doc.object();
            const QString line = obj.value(QStringLiteral("fuuka_line")).toString().trimmed();
            if (!line.isEmpty()) {
                parsedOk = true;
                parsedLine = line;
                parsedMood = normalizeMood(obj.value(QStringLiteral("fuuka_mood")).toString());
                if (obj.contains(QStringLiteral("voice_id"))) {
                    hasVoiceIdField = true;
                    parsedVoiceId = obj.value(QStringLiteral("voice_id")).toString().trimmed().toLower();
                }

                const QJsonArray arr = obj.value(QStringLiteral("kotone_choices")).toArray();
                for (const QJsonValue &val : arr) {
                    if (!val.isObject()) continue;
                    const QJsonObject cObj = val.toObject();
                    const QString cText = cObj.value(QStringLiteral("text")).toString().trimmed();
                    if (cText.isEmpty()) continue;
                    const QString cAct = normalizeDialogueAction(cObj.value(QStringLiteral("action")).toString());
                    parsedChoices.append(QVariantMap{
                        {QStringLiteral("text"), cText},
                        {QStringLiteral("action"), cAct},
                    });
                    if (parsedChoices.size() >= 4) break;
                }
            }
        }
    }

    if (!parsedOk) {
        parsedLine = cleaned.isEmpty() ? raw.trimmed() : cleaned;
        parsedMood = QStringLiteral("happy");
        parsedChoices = defaultDialogueChoices();
    } else if (parsedChoices.isEmpty()) {
        parsedChoices = defaultDialogueChoices();
    }

    const bool isOpeningTurn = (m_dialogueHistory.size() <= 1);
    m_dialogueHistory.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("assistant")},
        {QStringLiteral("content"), parsedLine},
    });
    trimDialogueHistory();

    m_dialogueLine = parsedLine;
    m_dialogueMood = parsedMood;
    m_dialogueChoices = parsedChoices;
    m_dialogueActive = true;
    emit dialogueUpdated();

    if (m_voiceEnabled && m_sfx) {
        if (hasVoiceIdField) {
            if (!parsedVoiceId.isEmpty() && parsedVoiceId != QLatin1String("none")) {
                m_sfx->playVoiceId(parsedVoiceId);
            }
        } else {
            playVoiceForMood(m_dialogueMood, isOpeningTurn);
        }
    }
}

void FuukaBrain::dispatchRequest(const QJsonObject &payload, bool isVision, bool isDialogue) {
    // Cancel any in-flight request cleanly before starting a new one
    if (m_activeReply) {
        QNetworkReply *old = m_activeReply;
        m_activeReply = nullptr;
        old->disconnect(this);
        old->abort();
        old->deleteLater();
    }
    m_healthTimer.stop();
    if (m_healthReply) {
        QNetworkReply *oldH = m_healthReply;
        m_healthReply = nullptr;
        oldH->disconnect(this);
        oldH->abort();
        oldH->deleteLater();
    }
    m_hasPendingLocal = false;
    m_pendingIsDialogue = false;
    m_activeIsDialogue = isDialogue;

    ++m_requestSeq;
    setLastError(QString());
    setBusy(true);

    if (m_provider == QLatin1String("nanogpt")) {
        reloadSecrets();
        if (m_nanoGptKey.isEmpty()) {
            failRequest(QStringLiteral("No NanoGPT API key found. Add nanogpt_api_key in %LOCALAPPDATA%\\KotoneAI\\secrets.json"));
            return;
        }
        QJsonObject cloudPayload = payload;
        cloudPayload.insert(QStringLiteral("model"), isVision ? m_nanoGptVisionModel : m_nanoGptTextModel);
        setStatusText(QStringLiteral("Analyzing with NanoGPT..."));
        sendHttpRequest(cloudPayload, true, isDialogue);
        return;
    }

    // Local provider
    m_idleTimer.stop();
    QJsonObject localPayload = payload;
    localPayload.insert(QStringLiteral("model"), QStringLiteral("Qwen3.5-4B"));
    localPayload.insert(QStringLiteral("chat_template_kwargs"), QJsonObject{
        {QStringLiteral("enable_thinking"), false},
    });

    m_pendingPayload = localPayload;
    m_pendingIsVision = isVision;
    m_pendingIsDialogue = isDialogue;
    ensureLocalServerAndSend();
}

void FuukaBrain::ensureLocalServerAndSend() {
    if (m_serverRunning && m_serverProc && m_serverProc->state() == QProcess::Running) {
        setStatusText(QStringLiteral("Fuuka is analyzing..."));
        const QJsonObject payload = m_pendingPayload;
        const bool isDialogue = m_pendingIsDialogue;
        m_pendingPayload = QJsonObject();
        m_hasPendingLocal = false;
        m_pendingIsDialogue = false;
        sendHttpRequest(payload, false, isDialogue);
        return;
    }

    m_hasPendingLocal = true;
    setStatusText(QStringLiteral("Waking Fuuka (loading Qwen 3.5 4B)..."));

    if (!m_serverProc || m_serverProc->state() == QProcess::NotRunning) {
        startLocalServer();
    } else {
        // Server is already starting; ensure health polling is active
        if (!m_healthTimer.isActive()) {
            m_bootElapsed.restart();
            m_healthTimer.start();
            pollLocalHealth();
        }
    }
}

void FuukaBrain::startLocalServer() {
    const QDir base(aiBaseDir());
    const QString exePath = base.filePath(QStringLiteral("bin/llama-server.exe"));
    const QString modelPath = base.filePath(QStringLiteral("models/Qwen3.5-4B-Q4_K_M.gguf"));
    const QString mmprojPath = base.filePath(QStringLiteral("models/mmproj-F16.gguf"));

    if (!QFileInfo::exists(exePath)) {
        m_hasPendingLocal = false;
        failRequest(QStringLiteral("Missing llama-server.exe at ") + QDir::toNativeSeparators(exePath));
        return;
    }
    if (!QFileInfo::exists(modelPath)) {
        m_hasPendingLocal = false;
        failRequest(QStringLiteral("Missing Qwen3.5-4B model at ") + QDir::toNativeSeparators(modelPath));
        return;
    }
    if (!QFileInfo::exists(mmprojPath)) {
        m_hasPendingLocal = false;
        failRequest(QStringLiteral("Missing mmproj-F16.gguf at ") + QDir::toNativeSeparators(mmprojPath));
        return;
    }

    if (m_serverProc) {
        m_serverProc->disconnect(this);
        m_serverProc->deleteLater();
        m_serverProc = nullptr;
    }

    m_serverProc = new QProcess(this);
    m_serverProc->setProcessChannelMode(QProcess::MergedChannels);

    connect(m_serverProc, &QProcess::finished, this, [this](int exitCode, QProcess::ExitStatus status) {
        const QString tail = m_serverProc ? QString::fromUtf8(m_serverProc->readAll()).trimmed().right(240) : QString();
        m_healthTimer.stop();
        m_idleTimer.stop();
        m_gameGuardTimer.stop();
        setServerRunning(false);
        if (m_hasPendingLocal) {
            m_hasPendingLocal = false;
            QString msg = QStringLiteral("Fuuka local server exited before ready (code %1, %2).")
                              .arg(exitCode)
                              .arg(status == QProcess::CrashExit ? QStringLiteral("crashed") : QStringLiteral("normal"));
            if (!tail.isEmpty()) msg += QStringLiteral(" ") + tail;
            failRequest(msg);
        }
    });

    connect(m_serverProc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError err) {
        if (err == QProcess::FailedToStart && m_hasPendingLocal) {
            m_hasPendingLocal = false;
            m_healthTimer.stop();
            m_gameGuardTimer.stop();
            setServerRunning(false);
            failRequest(QStringLiteral("Failed to launch llama-server.exe."));
        }
    });

    const QStringList args{
        QStringLiteral("-m"), modelPath,
        QStringLiteral("--mmproj"), mmprojPath,
        QStringLiteral("-ngl"), QStringLiteral("99"),
        QStringLiteral("-c"), QStringLiteral("4096"),
        QStringLiteral("--flash-attn"), QStringLiteral("on"),
        QStringLiteral("--host"), QStringLiteral("127.0.0.1"),
        QStringLiteral("--port"), QStringLiteral("11435"),
    };

    qInfo() << "FuukaBrain: spawning llama-server:" << exePath << args;
    m_serverProc->start(exePath, args);
    m_bootElapsed.restart();
    m_gameGuardTimer.start();
    m_healthTimer.start();
    pollLocalHealth();
}

void FuukaBrain::pollLocalHealth() {
    if (!m_hasPendingLocal) {
        m_healthTimer.stop();
        return;
    }

    if (m_bootElapsed.elapsed() > kHealthTimeoutMs) {
        m_healthTimer.stop();
        m_hasPendingLocal = false;
        stopServer();
        failRequest(QStringLiteral("Fuuka local server timed out while loading model (45s)."));
        return;
    }

    if (m_healthReply) return; // wait for previous poll to complete

    QNetworkRequest req{QUrl(kLocalHealthUrl)};
    req.setTransferTimeout(1500);
    m_healthReply = m_nam.get(req);

    connect(m_healthReply, &QNetworkReply::finished, this, [this]() {
        QNetworkReply *reply = m_healthReply;
        m_healthReply = nullptr;
        if (!reply) return;

        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool ok = (reply->error() == QNetworkReply::NoError && httpStatus == 200);
        reply->deleteLater();

        if (!ok || !m_hasPendingLocal) return;

        m_healthTimer.stop();
        setServerRunning(true);
        setStatusText(QStringLiteral("Fuuka is analyzing..."));

        const QJsonObject payload = m_pendingPayload;
        const bool isDialogue = m_pendingIsDialogue;
        m_pendingPayload = QJsonObject();
        m_hasPendingLocal = false;
        m_pendingIsDialogue = false;
        sendHttpRequest(payload, false, isDialogue);
    });
}

void FuukaBrain::sendHttpRequest(const QJsonObject &payload, bool useCloud, bool isDialogue) {
    QNetworkRequest req(QUrl(useCloud ? kNanoGptEndpoint : kLocalEndpoint));
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setTransferTimeout(kRequestTimeoutMs);
    if (useCloud) {
        req.setRawHeader("Authorization", QByteArray("Bearer ") + m_nanoGptKey.toUtf8());
    }

    const QByteArray body = QJsonDocument(payload).toJson(QJsonDocument::Compact);
    const quint64 reqId = m_requestSeq;
    QNetworkReply *reply = m_nam.post(req, body);
    m_activeReply = reply;

    connect(reply, &QNetworkReply::finished, this, [this, reply, reqId, useCloud, isDialogue]() {
        onChatReplyFinished(reply, reqId, useCloud, isDialogue);
    });
}

void FuukaBrain::onChatReplyFinished(QNetworkReply *reply, quint64 reqId, bool useCloud, bool isDialogue) {
    if (m_activeReply == reply) {
        m_activeReply = nullptr;
    }

    const QByteArray data = reply->readAll();
    const QNetworkReply::NetworkError netErr = reply->error();
    const QString netErrStr = reply->errorString();
    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    reply->deleteLater();

    // Ignore stale or cancelled replies
    if (reqId != m_requestSeq) {
        return;
    }

    if (!useCloud && m_serverRunning) {
        m_idleTimer.start(kIdleShutdownMs);
    }

    const QJsonDocument doc = QJsonDocument::fromJson(data);
    const QJsonObject root = doc.isObject() ? doc.object() : QJsonObject();

    if (netErr != QNetworkReply::NoError || httpStatus >= 400) {
        QString errMsg;
        if (root.contains(QStringLiteral("error"))) {
            const QJsonValue errVal = root.value(QStringLiteral("error"));
            if (errVal.isObject()) {
                errMsg = errVal.toObject().value(QStringLiteral("message")).toString();
            } else if (errVal.isString()) {
                errMsg = errVal.toString();
            }
        }
        if (errMsg.isEmpty()) {
            errMsg = httpStatus > 0
                         ? QStringLiteral("HTTP %1: %2").arg(httpStatus).arg(netErrStr)
                         : netErrStr;
        }
        failRequest(errMsg);
        return;
    }

    QString contentText;
    const QJsonArray choices = root.value(QStringLiteral("choices")).toArray();
    if (!choices.isEmpty()) {
        const QJsonObject msgObj = choices.first().toObject().value(QStringLiteral("message")).toObject();
        const QJsonValue contentVal = msgObj.value(QStringLiteral("content"));
        if (contentVal.isString()) {
            contentText = contentVal.toString();
        } else if (contentVal.isArray()) {
            QStringList parts;
            for (const QJsonValue &v : contentVal.toArray()) {
                if (v.isObject() && v.toObject().value(QStringLiteral("type")).toString() == QLatin1String("text")) {
                    parts.append(v.toObject().value(QStringLiteral("text")).toString());
                }
            }
            contentText = parts.join(QLatin1Char('\n'));
        }
    }

    contentText = stripThinkTags(contentText);
    if (contentText.isEmpty()) {
        failRequest(QStringLiteral("Fuuka returned an empty response."));
        return;
    }

    setLastResult(contentText);
    setLastError(QString());
    setStatusText(QStringLiteral("Analysis complete"));
    m_activeIsDialogue = false;
    setBusy(false);

    if (isDialogue) {
        parseAndApplyDialogueResponse(contentText);
    }
    emit scanFinished(contentText);
}

void FuukaBrain::failRequest(const QString &err) {
    const bool wasDialogue = m_activeIsDialogue || m_pendingIsDialogue;
    m_activeIsDialogue = false;
    m_pendingIsDialogue = false;
    setLastError(err);
    setStatusText(QStringLiteral("Scan failed"));
    setBusy(false);
    qWarning() << "FuukaBrain error:" << err;
    if (wasDialogue && m_dialogueActive) {
        m_dialogueLine = QStringLiteral("S-sorry Kotone, I couldn't reach my link right now... (") + err + QLatin1Char(')');
        m_dialogueMood = QStringLiteral("worried");
        m_dialogueChoices = QVariantList{
            QVariantMap{
                {QStringLiteral("text"), QStringLiteral("Close")},
                {QStringLiteral("action"), QStringLiteral("close")},
            },
        };
        emit dialogueUpdated();
    }
    emit scanFailed(err);
}

void FuukaBrain::cancel() {
    ++m_requestSeq;
    m_healthTimer.stop();
    m_hasPendingLocal = false;
    m_pendingIsDialogue = false;
    m_activeIsDialogue = false;
    m_pendingPayload = QJsonObject();

    if (m_activeReply) {
        QNetworkReply *r = m_activeReply;
        m_activeReply = nullptr;
        r->disconnect(this);
        r->abort();
        r->deleteLater();
    }
    if (m_healthReply) {
        QNetworkReply *h = m_healthReply;
        m_healthReply = nullptr;
        h->disconnect(this);
        h->abort();
        h->deleteLater();
    }

    if (m_busy) {
        setBusy(false);
        setStatusText(QStringLiteral("Cancelled"));
    }
    if (m_serverRunning) {
        m_idleTimer.start(kIdleShutdownMs);
    }
}

void FuukaBrain::copyLastResult() {
    if (m_lastResult.isEmpty()) return;
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setText(m_lastResult);
    }
}

void FuukaBrain::stopServer() {
    m_idleTimer.stop();
    m_healthTimer.stop();
    m_gameGuardTimer.stop();
    m_hasPendingLocal = false;

    if (m_healthReply) {
        QNetworkReply *h = m_healthReply;
        m_healthReply = nullptr;
        h->disconnect(this);
        h->abort();
        h->deleteLater();
    }

    if (m_serverProc) {
        QProcess *proc = m_serverProc;
        m_serverProc = nullptr;
        proc->disconnect(this);
        if (proc->state() != QProcess::NotRunning) {
            proc->terminate();
            if (!proc->waitForFinished(1500)) {
                proc->kill();
                proc->waitForFinished(1000);
            }
        }
        proc->deleteLater();
    }

    setServerRunning(false);
}
