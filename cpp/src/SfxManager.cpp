#include "SfxManager.h"
#include "SettingsStore.h"

#include <QDebug>
#include <QDir>
#include <QFile>
#include <algorithm>
#include <cstdint>
#include <cstring>
#include <windows.h>
#include <mmsystem.h>

SfxManager::SfxManager(bool enabled, QObject *parent)
    : QObject(parent), m_enabled(enabled) {
    m_clock.start();
    loadAll();
}

SfxManager::~SfxManager() {
    PlaySoundW(nullptr, nullptr, 0);
}

QByteArray SfxManager::scaleWavVolume(QByteArray wav, float volume) {
    if (wav.size() < 44 || volume >= 0.99f) return wav;
    if (std::memcmp(wav.constData(), "RIFF", 4) != 0 ||
        std::memcmp(wav.constData() + 8, "WAVE", 4) != 0) {
        return wav;
    }

    uint16_t audioFormat = 0;
    uint16_t bitsPerSample = 0;
    int pos = 12;
    while (pos + 8 <= wav.size()) {
        const char *id = wav.constData() + pos;
        uint32_t chunkSize = 0;
        std::memcpy(&chunkSize, wav.constData() + pos + 4, 4);
        const int dataStart = pos + 8;
        if (dataStart + static_cast<int>(chunkSize) > wav.size()) break;

        if (std::memcmp(id, "fmt ", 4) == 0 && chunkSize >= 16) {
            std::memcpy(&audioFormat, wav.constData() + dataStart, 2);
            std::memcpy(&bitsPerSample, wav.constData() + dataStart + 14, 2);
        } else if (std::memcmp(id, "data", 4) == 0 && audioFormat == 1 && bitsPerSample == 16) {
            auto *samples = reinterpret_cast<int16_t *>(wav.data() + dataStart);
            const size_t count = chunkSize / sizeof(int16_t);
            for (size_t i = 0; i < count; ++i) {
                const int scaled = static_cast<int>(samples[i] * volume);
                samples[i] = static_cast<int16_t>(std::clamp(scaled, -32768, 32767));
            }
            break;
        }
        pos = dataStart + static_cast<int>(chunkSize) + (chunkSize & 1u);
    }
    return wav;
}

void SfxManager::loadAll() {
    struct Entry { const char *key; const char *file; float vol; };
    static constexpr Entry kMap[] = {
        // Global Unified SFX Standard (Phase B)
        {"cursor",          "Sys_Cursor.wav",             0.50f},
        {"cursor_menu",     "Sys_Cursor.wav",             0.50f},
        {"cursor_dialogue", "Sys_Cursor.wav",             0.50f},
        {"cursor_shop",     "page.wav",                   0.52f},
        {"confirm",         "ok_1.wav",                   0.58f},
        {"confirm_1",       "ok_1.wav",                   0.58f},
        {"confirmMajor",    "ok_2.wav",                   0.60f},
        {"confirm_2",       "ok_2.wav",                   0.60f},
        {"confirm_special", "ok_2.wav",                   0.62f},
        {"cancel",          "error.wav",                  0.52f},
        {"error",           "error.wav",                  0.58f},
        {"toggle",          "Sys_Play_Record.wav",        0.55f},
        {"slider",          "Sys_Configue_Switch.wav",    0.45f},
        {"hub_open",        "Sys_SaveLoad.wav",           0.55f},
        {"hub_close",       "error.wav",                  0.50f},
        {"alttab_open",     "Sys_Mail_Open.wav",          0.58f},
        {"search_open",     "Elizabeth_Request_Receive.wav", 0.50f},
        {"search_close",    "error.wav",                  0.48f},
        {"config_open",     "Sys_Get_Item.wav",           0.56f},
        {"wipe_in",         "Sys_Title_Name.wav",         0.48f},
        {"wipe_out",        "Sys_Title_NameEntry.wav",    0.48f},
        {"calendar_day",    "shoppimg_quantity.wav",      0.52f},
        {"calendar_monthly","Shop_Top.wav",               0.58f},
        {"peek_hud",        "equiped.wav",                0.48f},
    };

    const QDir sfxDir(QDir(SettingsStore::rootDir()).filePath(QStringLiteral("assets/sfx/UI audio")));
    if (!sfxDir.exists()) return;

    int loaded = 0;
    qint64 totalBytes = 0;
    for (const auto &e : kMap) {
        QFile f(sfxDir.filePath(QString::fromLatin1(e.file)));
        if (!f.open(QIODevice::ReadOnly)) continue;
        QByteArray wav = scaleWavVolume(f.readAll(), e.vol);
        if (wav.isEmpty()) continue;
        totalBytes += wav.size();
        m_clips.insert(QString::fromLatin1(e.key), std::move(wav));
        ++loaded;
    }
    qInfo() << "SfxManager loaded" << loaded << "P3R UI sound cues into RAM ("
            << (totalBytes / 1024) << "KB, 0 audio threads, enabled=" << m_enabled << ")";
}

void SfxManager::setEnabled(bool enabled) {
    m_enabled = enabled;
}

void SfxManager::play(const QString &key) {
    if (!m_enabled) return;
    auto it = m_clips.constFind(key);
    if (it == m_clips.constEnd() || it->isEmpty()) return;

    const qint64 now = m_clock.elapsed();
    const qint64 minGap = (key == QLatin1String("slider")) ? 55 : (key.startsWith(QLatin1String("cursor")) ? 30 : 20);
    if (now - m_lastPlayMs.value(key, -1000) < minGap) return;
    m_lastPlayMs.insert(key, now);

    PlaySoundW(reinterpret_cast<LPCWSTR>(it->constData()), nullptr,
               SND_MEMORY | SND_ASYNC | SND_NODEFAULT);
}
