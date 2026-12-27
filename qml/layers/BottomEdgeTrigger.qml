import QtQuick

// Wafer-thin 3px invisible Bottom-Edge Mouse Hot-Zone (0.0% idle CPU!)
// - Muscle-memory replacement for the hidden Windows taskbar:
//   Bump the bottom edge of the screen -> AltTabSwitcher swipes UP from the bottom!
// - Uses a crisp 130ms dwell timer + 450ms cooldown so stray mouse flicks don't misfire.
Window {
    id: edgeWin

    title: "P3R Kotone — Bottom Edge Trigger"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    height: 3
    visible: shouldBeActive

    property bool inCooldown: false

    readonly property bool shouldBeActive:
        !Shell.altTabOpen
        && !Shell.calendarOpen
        && !Shell.monthlyCalendarOpen
        && !Shell.audioDisplayOpen
        && !Shell.networkPanelOpen
        && !Shell.mailOverlayOpen
        && !Shell.snipOpen

    function syncGeometry() {
        var geo = WindowHelper.activeScreenGeometry();
        edgeWin.x = geo.x + 24;
        edgeWin.width = Math.max(300, geo.width - 48);
        edgeWin.y = geo.y + geo.height - edgeWin.height;
    }

    onShouldBeActiveChanged: {
        if (shouldBeActive) {
            syncGeometry();
            inCooldown = true;
            cooldownTimer.restart();
        } else {
            dwellTimer.stop();
        }
    }

    Component.onCompleted: syncGeometry()

    Timer {
        id: cooldownTimer
        interval: 480
        repeat: false
        onTriggered: edgeWin.inCooldown = false
    }

    Timer {
        id: dwellTimer
        interval: 130
        repeat: false
        onTriggered: {
            if (edgeMa.containsMouse && edgeWin.shouldBeActive && !edgeWin.inCooldown && !HardwareControl.isFullscreenGameActive()) {
                ActiveWindows.refresh();
                Shell.openAltTabFromBottom();
            }
        }
    }

    // Almost-invisible 1/255 alpha fill so Win32 hit-testing reliably receives mouse hover!
    Rectangle {
        anchors.fill: parent
        color: "#01000000"
    }

    MouseArea {
        id: edgeMa
        anchors.fill: parent
        hoverEnabled: true
        onEntered: {
            if (!edgeWin.inCooldown && edgeWin.shouldBeActive) {
                dwellTimer.restart();
            }
        }
        onExited: dwellTimer.stop()
    }
}
