#include "MediaPlayer.h"

#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QProcess>
#include <QTimer>
#include <QUrl>
#include <thread>
#include <windows.h>

MediaPlayerBackend::MediaPlayerBackend(QObject *parent) : QObject(parent) {}

MediaPlayerBackend::~MediaPlayerBackend() {
    m_alive.store(false);
}

static void sendMediaKey(WORD vk) {
    INPUT inputs[2]{};
    inputs[0].type = INPUT_KEYBOARD;
    inputs[0].ki.wVk = vk;
    inputs[0].ki.dwFlags = KEYEVENTF_EXTENDEDKEY;
    inputs[1].type = INPUT_KEYBOARD;
    inputs[1].ki.wVk = vk;
    inputs[1].ki.dwFlags = KEYEVENTF_EXTENDEDKEY | KEYEVENTF_KEYUP;
    SendInput(2, inputs, sizeof(INPUT));
}

void MediaPlayerBackend::playPause() {
    sendMediaKey(VK_MEDIA_PLAY_PAUSE);
    if (m_hasMedia) {
        m_isPlaying = !m_isPlaying;
        emit mediaChanged();
    }
    QTimer::singleShot(350, this, &MediaPlayerBackend::refresh);
}

void MediaPlayerBackend::nextTrack() {
    sendMediaKey(VK_MEDIA_NEXT_TRACK);
    QTimer::singleShot(380, this, &MediaPlayerBackend::refresh);
}

void MediaPlayerBackend::prevTrack() {
    sendMediaKey(VK_MEDIA_PREV_TRACK);
    QTimer::singleShot(380, this, &MediaPlayerBackend::refresh);
}

void MediaPlayerBackend::refresh() {
    bool expected = false;
    if (!m_busy.compare_exchange_strong(expected, true)) return;

    const QString coverPath = QDir::temp().filePath(QStringLiteral("kotone_smtc_cover.png"));
    const QString prevKey = m_lastTrackKey;

    std::thread([this, coverPath, prevKey]() {
        // PowerShell 5.1 WinRT SMTC query (runs silently with CREATE_NO_WINDOW on background thread!)
        QString ps = QStringLiteral(
            "$ErrorActionPreference='SilentlyContinue';"
            "Add-Type -AssemblyName System.Runtime.WindowsRuntime;"
            "$asTaskGen=([System.WindowsRuntimeSystemExtensions].GetMethods()|Where-Object{$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'})[0];"
            "function Await($op,$t){$m=$asTaskGen.MakeGenericMethod($t);$tk=$m.Invoke($null,@($op));$tk.Wait(1500)|Out-Null;if($tk.IsCompleted){return $tk.Result}return $null};"
            "[void][Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager,Windows.Media.Control,ContentType=WindowsRuntime];"
            "[void][Windows.Storage.Streams.DataReader,Windows.Storage.Streams,ContentType=WindowsRuntime];"
            "$mgr=Await ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]);"
            "if(-not $mgr){'{\"has\":false}';exit};"
            "$s=$mgr.GetCurrentSession();"
            "if(-not $s){$all=$mgr.GetSessions();if($all -and $all.Count -gt 0){$s=$all[0]}};"
            "if(-not $s){'{\"has\":false}';exit};"
            "$pb=$s.GetPlaybackInfo();"
            "$playing=($pb -and [int]$pb.PlaybackStatus -eq 4);"
            "$mp=Await ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties]);"
            "if(-not $mp){'{\"has\":false}';exit};"
            "$title=[string]$mp.Title;$artist=[string]$mp.Artist;$album=[string]$mp.AlbumTitle;"
            "$key=($title+'|'+$artist);"
            "$coverSaved=$false;$hasCover=$false;"
            "$outPath='%1';$prevKey='%2';"
            "if($mp.Thumbnail){"
            "  $hasCover=$true;"
            "  if($key -ne $prevKey -or -not (Test-Path $outPath)){"
            "    $st=Await ($mp.Thumbnail.OpenReadAsync()) ([Windows.Storage.Streams.IRandomAccessStreamWithContentType]);"
            "    if($st -and $st.Size -gt 0 -and $st.Size -lt 4194304){"
            "      $rd=[Windows.Storage.Streams.DataReader]::new($st.GetInputStreamAt(0));"
            "      $null=Await ($rd.LoadAsync([uint32]$st.Size)) ([uint32]);"
            "      $buf=New-Object byte[] $st.Size;$rd.ReadBytes($buf);"
            "      [System.IO.File]::WriteAllBytes($outPath,$buf);"
            "      $coverSaved=$true;"
            "    }"
            "  }"
            "}"
            "@{has=($title.Length -gt 0 -or $playing);playing=$playing;title=$title;artist=$artist;album=$album;hasCover=$hasCover;coverSaved=$coverSaved}|ConvertTo-Json -Compress"
        ).arg(
            QString(coverPath).replace(QLatin1Char('\''), QStringLiteral("''")),
            QString(prevKey).replace(QLatin1Char('\''), QStringLiteral("''"))
        );

        const QByteArray utf16(reinterpret_cast<const char *>(ps.utf16()), ps.size() * 2);
        const QString b64 = QString::fromLatin1(utf16.toBase64());

        QProcess proc;
        proc.start(QStringLiteral("powershell.exe"),
                   {QStringLiteral("-NoProfile"), QStringLiteral("-NonInteractive"),
                    QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"),
                    QStringLiteral("-EncodedCommand"), b64});

        bool has = false;
        bool playing = false;
        QString title;
        QString artist;
        QString album;
        bool hasCover = false;
        bool coverSaved = false;

        if (proc.waitForFinished(2400)) {
            const QByteArray raw = proc.readAllStandardOutput().trimmed();
            const int jsonStart = raw.indexOf('{');
            if (jsonStart >= 0) {
                const QJsonDocument doc = QJsonDocument::fromJson(raw.mid(jsonStart));
                if (doc.isObject()) {
                    const QJsonObject o = doc.object();
                    has = o.value(QStringLiteral("has")).toBool(false);
                    playing = o.value(QStringLiteral("playing")).toBool(false);
                    title = o.value(QStringLiteral("title")).toString();
                    artist = o.value(QStringLiteral("artist")).toString();
                    album = o.value(QStringLiteral("album")).toString();
                    hasCover = o.value(QStringLiteral("hasCover")).toBool(false);
                    coverSaved = o.value(QStringLiteral("coverSaved")).toBool(false);
                }
            }
        }

        if (!m_alive.load()) {
            m_busy.store(false);
            return;
        }

        QMetaObject::invokeMethod(this, [this, has, playing, title, artist, album, hasCover, coverSaved, coverPath]() {
            const QString nextTitle = (has && !title.isEmpty()) ? title : QStringLiteral("No Media Playing");
            const QString nextArtist = has ? artist : QString();
            const QString nextAlbum = has ? album : QString();
            const QString trackKey = nextTitle + QLatin1Char('|') + nextArtist;

            QString nextThumb;
            if (has && hasCover && QFileInfo::exists(coverPath)) {
                if (coverSaved || trackKey != m_lastTrackKey || m_thumbUrl.isEmpty()) {
                    ++m_coverRev;
                }
                nextThumb = QUrl::fromLocalFile(coverPath).toString() + QStringLiteral("?v=") + QString::number(m_coverRev);
            }

            const bool changed = (m_hasMedia != has) || (m_isPlaying != playing) ||
                                 (m_title != nextTitle) || (m_artist != nextArtist) ||
                                 (m_album != nextAlbum) || (m_thumbUrl != nextThumb);

            m_hasMedia = has;
            m_isPlaying = playing;
            m_title = nextTitle;
            m_artist = nextArtist;
            m_album = nextAlbum;
            m_thumbUrl = nextThumb;
            m_lastTrackKey = trackKey;
            m_busy.store(false);

            if (changed) emit mediaChanged();
        }, Qt::QueuedConnection);
    }).detach();
}
