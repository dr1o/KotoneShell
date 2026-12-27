import QtQuick
import "../data" as Dat

// Authentic P3R FeMC Top-Right Pulsing MAIL Notification Badge
// - Appears cleanly in the top-right corner whenever Windows has unread notifications
// - Zero idle CPU when hidden (pulse animation runs only while visible)
// - Click to immediately open the P3R TODAY'S New Message inbox
Window {
    id: badgeWin

    title: "P3R Kotone — Mail Badge"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    width: 112
    height: 112
    visible: shouldShow

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color circlePink: isDh ? "#10B981" : "#FF4D88"
    readonly property color haloPink: isDh ? "#660B7A53" : "#70991F4E"
    readonly property color bangBg: isDh ? "#DCFCE7" : "#FFE4EE"
    readonly property color bangInk: isDh ? "#059669" : "#FF3877"

    readonly property bool shouldShow:
        Notifications.unreadCount > 0
        && !Shell.mailOverlayOpen
        && !Shell.calendarOpen
        && !Shell.monthlyCalendarOpen
        && !Shell.audioDisplayOpen
        && !Shell.networkPanelOpen
        && !Shell.altTabOpen

    function syncPosition() {
        var geo = WindowHelper.activeScreenGeometry();
        badgeWin.x = geo.x + geo.width - badgeWin.width - 14;
        badgeWin.y = geo.y + 14;
    }

    onShouldShowChanged: {
        if (shouldShow) {
            syncPosition();
            popAnim.restart();
        }
    }

    Component.onCompleted: syncPosition()

    Connections {
        target: Notifications
        function onNewNotificationArrived() {
            if (badgeWin.shouldShow) {
                syncPosition();
                popAnim.restart();
            }
        }
    }

    Item {
        id: badgeRoot
        anchors.centerIn: parent
        width: 96
        height: 96
        scale: hoverMa.containsMouse ? 1.07 : 1.0
        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }

        SequentialAnimation {
            id: popAnim
            NumberAnimation { target: badgeRoot; property: "scale"; from: 0.72; to: 1.12; duration: 180; easing.type: Easing.OutBack }
            NumberAnimation { target: badgeRoot; property: "scale"; to: 1.0; duration: 160; easing.type: Easing.OutQuad }
        }

        // Static outer translucent FeMC halo ring (stays fixed while inner pink circle breathes!)
        Rectangle {
            id: outerHalo
            anchors.centerIn: parent
            width: 100
            height: 100
            radius: 50
            color: badgeWin.haloPink
            antialiasing: true
        }

        // Core solid FeMC Hot Pink Circle — pure GPU scale breath (0 geometry rebuilds, 0 allocations!)
        Rectangle {
            id: innerCircle
            anchors.centerIn: parent
            width: 80
            height: 80
            radius: 40
            color: badgeWin.circlePink
            antialiasing: true

            SequentialAnimation on scale {
                running: badgeWin.visible
                loops: Animation.Infinite
                NumberAnimation { from: 0.90; to: 1.10; duration: 1840; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.10; to: 0.90; duration: 1840; easing.type: Easing.InOutSine }
            }
        }

        // Crisp stationary MAIL + Vector White Envelope + "!" Bubble centered over the pulsing circle
        Item {
            anchors.centerIn: parent
            width: 76
            height: 76

            // "MAIL" bold uppercase header
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 11
                text: "MAIL"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 16
                font.weight: Font.Black
                font.letterSpacing: 0.8
                color: "#FFFFFF"
            }

            // Crisp Vector White Envelope
            Canvas {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 32
                width: 42
                height: 29
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.fillStyle = "#FFFFFF";
                    ctx.fillRect(0, 0, width, height);

                    // Pink V-fold line
                    ctx.strokeStyle = badgeWin.circlePink;
                    ctx.lineWidth = 3.2;
                    ctx.lineJoin = "miter";
                    ctx.beginPath();
                    ctx.moveTo(0, 2);
                    ctx.lineTo(width * 0.5, height * 0.62);
                    ctx.lineTo(width, 2);
                    ctx.stroke();
                }
            }

            // Iconic Light-Pink "!" / Count Exclamation Bubble at bottom-right
            Rectangle {
                x: 47
                y: 44
                width: 26
                height: 26
                radius: 13
                color: badgeWin.bangBg
                antialiasing: true

                Text {
                    anchors.centerIn: parent
                    text: hoverMa.containsMouse
                        ? (Notifications.unreadCount > 99 ? "99" : Notifications.unreadCount.toString())
                        : "!"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: hoverMa.containsMouse ? 12 : 17
                    font.weight: Font.Black
                    font.italic: !hoverMa.containsMouse
                    color: badgeWin.bangInk
                }
            }
        }

        MouseArea {
            id: hoverMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                Sfx.play("alttab_open");
                Shell.openMailOverlay();
            }
        }
    }
}
