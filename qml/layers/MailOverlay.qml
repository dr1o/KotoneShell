import QtQuick
import "../data" as Dat

// Authentic P3R FeMC "MAIL / TODAY'S New Message" Notification Inbox Overlay
// - Tilted black matte frame with crisp white border, oversized gray MAIL watermark,
//   pink inverted triangle behind "TODAY'S New Message", & white P3R message cards!
// - 100% keyboard navigable: Up/Down (W/S) select, Enter/F dismiss/read, X clear all, C/Esc close.
Window {
    id: win

    title: "P3R Kotone — Mail & Notifications"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.mailOverlayOpen
    property bool allowAutoClose: false
    property int selectedIdx: 0

    readonly property var items: Notifications.notifications
    readonly property var curItem: (items && items.length > selectedIdx) ? items[selectedIdx] : null

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color accentPink: isDh ? "#10B981" : "#E83878"
    readonly property color hotPink: isDh ? "#34D399" : "#FF4D88"
    readonly property color inkBlack: "#11080E"
    readonly property color frameDark: "#141416"

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y;
        win.width = geo.width;
        win.height = geo.height;

        allowAutoClose = false;
        selectedIdx = 0;
        cardWrap.slideX = 64;
        cardWrap.opacity = 0.0;

        win.show();
        win.raise();
        Sfx.play("alttab_open");
        Notifications.refresh();
        openAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
    }

    onIsOpenChanged: {
        if (isOpen) openNow();
        else {
            allowAutoClose = false;
            closeAnim.restart();
        }
    }

    onActiveChanged: {
        if (!active && isOpen && allowAutoClose) {
            Shell.closeMailOverlay();
        }
    }

    onSelectedIdxChanged: {
        if (win.visible && win.isOpen) {
            Sfx.play("cursor_menu");
            var rowTop = selectedIdx * 102;
            var rowBot = rowTop + 96;
            if (rowTop < mailFlick.contentY) {
                mailFlick.contentY = Math.max(0, rowTop - 8);
            } else if (rowBot > mailFlick.contentY + mailFlick.height) {
                mailFlick.contentY = Math.min(Math.max(0, mailFlick.contentHeight - mailFlick.height), rowBot - mailFlick.height + 16);
            }
        }
    }

    Timer {
        id: focusTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (win.isOpen) {
                WindowHelper.activateOverlay(win);
                keyScope.forceActiveFocus();
            }
        }
    }

    Timer {
        id: graceTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (win.isOpen) win.allowAutoClose = true;
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: cardWrap; property: "slideX"; to: 0; duration: 210; easing.type: Easing.OutExpo }
        NumberAnimation { target: cardWrap; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: cardWrap; property: "slideX"; to: 48; duration: 125; easing.type: Easing.InCubic }
            NumberAnimation { target: cardWrap; property: "opacity"; to: 0.0; duration: 105 }
        }
        ScriptAction {
            script: {
                if (!win.isOpen) {
                    win.hide();
                    win.closedCompletely();
                }
            }
        }
    }

    // Translucent backdrop click-outside-to-close
    Rectangle {
        anchors.fill: parent
        color: "#8A0B060A"
        opacity: cardWrap.opacity

        MouseArea {
            anchors.fill: parent
            onClicked: {
                Sfx.play("cancel");
                Shell.closeMailOverlay();
            }
        }
    }

    // Main Tilted P3R MAIL Phone/Inbox Frame (anchored right-of-center)
    Item {
        id: cardWrap
        width: Math.min(720, Math.round(win.width * 0.50))
        height: Math.min(760, Math.round(win.height * 0.84))
        x: Math.round((win.width - width) * 0.5)
        y: Math.round((win.height - height) * 0.5)
        opacity: 0.0
        property real slideX: 64
        transform: Translate { x: cardWrap.slideX }

        MouseArea { anchors.fill: parent }

        // Tilted Matte Black Body + Crisp White Inner Frame (exact match to P3R MAIL screenshot!)
        Item {
            anchors.fill: parent
            transform: Rotation {
                origin.x: cardWrap.width * 0.5
                origin.y: cardWrap.height * 0.5
                angle: -3.2
            }

            Rectangle {
                anchors.fill: parent
                color: win.frameDark
                border.color: "#FFFFFF"
                border.width: 5
                antialiasing: true
                clip: true

                // Subtle diagonal dark-charcoal split inside the card
                Canvas {
                    anchors.fill: parent
                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.fillStyle = "#1E1E22";
                        ctx.beginPath();
                        ctx.moveTo(0, 0);
                        ctx.lineTo(width * 0.62, 0);
                        ctx.lineTo(0, height * 0.56);
                        ctx.closePath();
                        ctx.fill();
                    }
                }

                // Oversized Gray "MAIL" Watermark at Top-Left
                Text {
                    x: -12
                    y: -26
                    text: "MAIL"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 138
                    font.weight: Font.Black
                    font.italic: true
                    color: "#2E2E33"
                }
            }
        }

        // Top Header: Pink Inverted Triangle + "TODAY'S" / "New Message"
        Item {
            x: Math.round(cardWrap.width * 0.34)
            y: 26
            width: 340
            height: 78

            Canvas {
                x: 82
                y: -6
                width: 170
                height: 82
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.fillStyle = win.accentPink;
                    ctx.beginPath();
                    ctx.moveTo(0, 0);
                    ctx.lineTo(width, 0);
                    ctx.lineTo(width * 0.46, height);
                    ctx.closePath();
                    ctx.fill();
                }
            }

            Text {
                x: 12
                y: 2
                text: "TODAY'S"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 40
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: -1
                color: "#FFFFFF"
            }

            Text {
                x: 102
                y: 44
                text: Notifications.unreadCount > 0
                    ? ("New Message (" + Notifications.unreadCount + ")")
                    : "All Caught Up"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 20
                font.italic: true
                color: "#FFFFFF"
            }
        }

        // Scrollable List of P3R White Message Cards
        Flickable {
            id: mailFlick
            x: 26
            y: 118
            width: cardWrap.width - 52
            height: cardWrap.height - 196
            contentWidth: width
            contentHeight: mailCol.implicitHeight + 24
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Behavior on contentY { NumberAnimation { duration: 120; easing.type: Easing.OutExpo } }

            WheelHandler {
                onWheel: event => {
                    var maxY = Math.max(0, mailFlick.contentHeight - mailFlick.height);
                    mailFlick.contentY = Math.max(0, Math.min(maxY, mailFlick.contentY - event.angleDelta.y * 0.8));
                }
            }

            Column {
                id: mailCol
                width: parent.width
                spacing: 14

                // Empty State
                Item {
                    visible: win.items.length === 0
                    width: mailCol.width
                    height: 160

                    Text {
                        anchors.centerIn: parent
                        text: "No unread notifications in Action Center."
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 22
                        renderType: Text.NativeRendering
                        color: "#B4AAB0"
                    }
                }

                Repeater {
                    model: win.items
                    delegate: Item {
                        id: msgCard
                        required property var modelData
                        required property int index

                        width: mailCol.width
                        height: 88
                        property bool isSel: win.selectedIdx === index
                        property real hoverShift: isSel ? 8 : 0
                        Behavior on hoverShift { NumberAnimation { duration: 120; easing.type: Easing.OutExpo } }

                        Item {
                            x: msgCard.hoverShift
                            width: parent.width - 14
                            height: parent.height - 6

                            // Left Pink "!" Circle Badge (exact match to P3R Mail card!)
                            Rectangle {
                                x: 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: 32
                                height: 32
                                radius: 16
                                color: msgCard.isSel ? win.hotPink : "#9E2855"
                                border.color: "#44FFFFFF"
                                border.width: 2
                                antialiasing: true

                                Text {
                                    anchors.centerIn: parent
                                    text: "!"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 18
                                    font.weight: Font.Black
                                    font.italic: true
                                    color: "#FFFFFF"
                                }
                            }

                            // Hard Hot-Pink Bottom/Right Drop Shadow
                            Rectangle {
                                x: 46; y: 5
                                width: parent.width - 44
                                height: parent.height
                                color: msgCard.isSel ? win.hotPink : "#66E83878"
                            }

                            // Main Pure-White Message Card
                            Rectangle {
                                x: 42; y: 0
                                width: parent.width - 44
                                height: parent.height
                                color: "#FFFFFF"
                                clip: true

                                // Left Slanted Pink App Badge (like Kenji's pink portrait slice!)
                                Canvas {
                                    width: 82
                                    height: parent.height
                                    onPaint: {
                                        var ctx = getContext("2d");
                                        ctx.clearRect(0, 0, width, height);
                                        ctx.fillStyle = msgCard.isSel ? win.hotPink : "#F472B6";
                                        ctx.beginPath();
                                        ctx.moveTo(0, 0);
                                        ctx.lineTo(width, 0);
                                        ctx.lineTo(width - 26, height);
                                        ctx.lineTo(0, height);
                                        ctx.closePath();
                                        ctx.fill();
                                    }

                                    Text {
                                        x: 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: msgCard.modelData.initial
                                        font.family: Dat.Colors.fontUI
                                        font.pixelSize: 34
                                        font.weight: Font.Black
                                        font.italic: true
                                        color: "#FFFFFF"
                                    }
                                }

                                // Sender / App Row + Pink Divider + Message Body
                                Column {
                                    x: 84
                                    y: 7
                                    width: parent.width - 126
                                    spacing: 4

                                    Row {
                                        width: parent.width
                                        spacing: 8

                                        Rectangle {
                                            width: 22; height: 15
                                            color: win.accentPink
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text {
                                                anchors.centerIn: parent
                                                text: "\ue715"
                                                font.family: Dat.Colors.fontIcons
                                                font.pixelSize: 10
                                                color: "#FFFFFF"
                                            }
                                        }

                                        Text {
                                            width: parent.width - 82
                                            text: msgCard.modelData.appName
                                            font.family: Dat.Colors.fontUI
                                            font.pixelSize: 14
                                            font.weight: Font.Black
                                            elide: Text.ElideRight
                                            color: win.accentPink
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            width: 48
                                            horizontalAlignment: Text.AlignRight
                                            text: msgCard.modelData.timeStr
                                            font.family: Dat.Colors.fontUI
                                            font.pixelSize: 11
                                            font.weight: Font.Bold
                                            color: "#888088"
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 1.5
                                        color: win.accentPink
                                    }

                                    Text {
                                        width: parent.width
                                        text: msgCard.modelData.title
                                        font.family: Dat.Colors.fontDialogue
                                        font.pixelSize: 17
                                        font.weight: Font.DemiBold
                                        renderType: Text.NativeRendering
                                        elide: Text.ElideRight
                                        color: win.inkBlack
                                    }

                                    Text {
                                        visible: msgCard.modelData.body !== ""
                                        width: parent.width
                                        text: msgCard.modelData.body
                                        font.family: Dat.Colors.fontDialogue
                                        font.pixelSize: 14
                                        renderType: Text.NativeRendering
                                        elide: Text.ElideRight
                                        color: "#4A3A44"
                                    }
                                }

                                // Right-edge Quick Dismiss "×" button
                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: 34
                                    color: dismissMa.containsMouse ? win.accentPink : "#12000000"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "×"
                                        font.family: Dat.Colors.fontUI
                                        font.pixelSize: 20
                                        font.weight: Font.Black
                                        color: dismissMa.containsMouse ? "#FFFFFF" : win.accentPink
                                    }

                                    MouseArea {
                                        id: dismissMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Sfx.play("confirm_1");
                                            Notifications.dismiss(msgCard.modelData.id);
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.rightMargin: 36
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.selectedIdx = msgCard.index
                                onClicked: {
                                    Sfx.play("confirm_1");
                                    Notifications.dismiss(msgCard.modelData.id);
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom P3R Prompt Strip: [F] Dismiss  [C] Close   +   CLEAR ALL Blade
        Row {
            anchors.left: parent.left
            anchors.leftMargin: 32
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            spacing: 18

            Row {
                spacing: 6
                Rectangle {
                    width: 24; height: 24; radius: 3; color: "#FFFFFF"
                    Text { anchors.centerIn: parent; text: "F"; font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Black; color: win.inkBlack }
                }
                Text { text: "Dismiss"; font.family: Dat.Colors.fontUI; font.pixelSize: 15; font.weight: Font.Bold; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter }
            }

            Row {
                spacing: 6
                Rectangle {
                    width: 24; height: 24; radius: 3; color: "#FFFFFF"
                    Text { anchors.centerIn: parent; text: "C"; font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Black; color: win.inkBlack }
                }
                Text { text: "Close"; font.family: Dat.Colors.fontUI; font.pixelSize: 15; font.weight: Font.Bold; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter }
            }
        }

        // Sharp Skewed CLEAR ALL Blade at bottom-right
        Item {
            visible: win.items.length > 0
            anchors.right: parent.right
            anchors.rightMargin: 36
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            width: 156
            height: 36

            Rectangle {
                x: -4; y: 4
                width: parent.width; height: parent.height
                color: win.hotPink
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }
            Rectangle {
                anchors.fill: parent
                color: clearMa.containsMouse ? win.hotPink : "#FFFFFF"
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }
            Text {
                anchors.centerIn: parent
                text: "CLEAR ALL"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 13
                font.weight: Font.Black
                font.italic: true
                color: clearMa.containsMouse ? "#FFFFFF" : win.inkBlack
            }
            MouseArea {
                id: clearMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Sfx.play("error");
                    Notifications.clearAll();
                }
            }
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        z: 30

        Keys.onPressed: event => {
            var n = win.items.length;
            if (event.key === Qt.Key_Escape || event.key === Qt.Key_C) {
                Sfx.play("cancel");
                Shell.closeMailOverlay();
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                if (n > 0) win.selectedIdx = (win.selectedIdx + 1) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                if (n > 0) win.selectedIdx = (win.selectedIdx - 1 + n) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_F || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Delete) {
                if (win.curItem) {
                    Sfx.play("confirm_1");
                    Notifications.dismiss(win.curItem.id);
                    if (win.selectedIdx >= n - 1 && win.selectedIdx > 0) win.selectedIdx -= 1;
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_X) {
                if (n > 0) {
                    Sfx.play("error");
                    Notifications.clearAll();
                }
                event.accepted = true;
            }
        }
    }
}
