#include "MediaPlayer.h"

#include <windows.h>

MediaPlayerBackend::MediaPlayerBackend(QObject *parent) : QObject(parent) {}

static void sendMediaKey(BYTE vk) {
    keybd_event(vk, 0, 0, 0);
    keybd_event(vk, 0, KEYEVENTF_KEYUP, 0);
}

void MediaPlayerBackend::playPause() {
    sendMediaKey(VK_MEDIA_PLAY_PAUSE);
    m_isPlaying = !m_isPlaying;
    emit mediaChanged();
}

void MediaPlayerBackend::nextTrack() { sendMediaKey(VK_MEDIA_NEXT_TRACK); }
void MediaPlayerBackend::prevTrack() { sendMediaKey(VK_MEDIA_PREV_TRACK); }
void MediaPlayerBackend::refresh() { emit mediaChanged(); }
