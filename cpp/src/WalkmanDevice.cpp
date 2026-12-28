#include "WalkmanDevice.h"

// Sony Walkman USB/MTP hardware device probing temporarily disabled (Phase B optimization;
// keeps MediaPlayer GSMTC blade intact while eliminating WM_DEVICECHANGE 350ms timer floods).
WalkmanDevice::WalkmanDevice(QObject *parent) : QObject(parent) {}

WalkmanDevice::~WalkmanDevice() = default;

bool WalkmanDevice::nativeEventFilter(const QByteArray &, void *, qintptr *) {
    return false;
}

void WalkmanDevice::refresh() {}

void WalkmanDevice::openMusicFolder() {}

void WalkmanDevice::transferMusic() {}
