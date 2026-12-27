import QtQuick
import "../data" as Dat

// Phase 5D (Streamlined): Single Top-Right P3R Button in Alt+Q to Open the Shop Alt+Tab Switcher
Window {
    id: win

    title: "P3R Kotone — Switch Windows Button"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    visible: false

    width: 248
    height: 62

    property bool shouldShow: Shell.dialogueHubOpen && Shell.dialogueSubMode === "" && !Shell.calendarOpen && !Shell.monthlyCalendarOpen && ActiveWindows.windows.length > 0
    readonly property bool anyHovered: btnMa.containsMouse

    signal closedCompletely()

    readonly property string themeSuffix: Dat.Colors.darkHour ? "dh" : "pink"
    readonly property color backSlab: Dat.Colors.darkHour ? "#149460" : "#E5467D"
    readonly property color borderCol: Dat.Colors.darkHour ? "#3CE896" : "#FA508B"
    readonly property color fillSolid: Dat.Colors.darkHour ? "#FF0B291F" : "#FF2E0519"
    readonly property color pillBg: Dat.Colors.darkHour ? "#ECFDF5" : "#FFF1F8"
    readonly property color inkPrimary: Dat.Colors.darkHour ? "#F0FCF6" : "#FCF0F4"
    readonly property color inkDark: Dat.Colors.darkHour ? "#0A261D" : "#220015"

    onAnyHoveredChanged: Shell.setWindowsDockHovered(win.visible && win.anyHovered)
    onVisibleChanged: {
        if (!win.visible) Shell.setWindowsDockHovered(false);
    }

    Connections {
        target: Shell
        function onDialogueActivated() {
            if (win.visible && win.shouldShow) {
                WindowHelper.raiseInteractiveNoFocus(win);
            }
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x + geo.width - win.width;
        win.y = geo.y + 20;

        btnWrap.slideX = win.width;
        btnWrap.opacity = 0.0;

        closeAnim.stop();
        win.show();
        WindowHelper.raiseInteractiveNoFocus(win);
        raiseTimer.restart();
        openAnim.restart();
    }

    Timer {
        id: raiseTimer
        interval: 75
        repeat: false
        onTriggered: {
            if (win.visible && win.shouldShow) {
                WindowHelper.raiseInteractiveNoFocus(win);
            }
        }
    }

    onShouldShowChanged: {
        if (shouldShow) openNow();
        else {
            openAnim.stop();
            closeAnim.restart();
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: btnWrap; property: "slideX"; to: 0; duration: 205; easing.type: Easing.OutExpo }
        NumberAnimation { target: btnWrap; property: "opacity"; to: 1.0; duration: 145; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: btnWrap; property: "slideX"; to: win.width; duration: 130; easing.type: Easing.InCubic }
            NumberAnimation { target: btnWrap; property: "opacity"; to: 0.0; duration: 105 }
        }
        ScriptAction {
            script: {
                if (!win.shouldShow) {
                    win.hide();
                    win.closedCompletely();
                }
            }
        }
    }

    Item {
        id: btnWrap
        anchors.fill: parent
        opacity: 0.0
        property real slideX: win.width
        transform: Translate { x: btnWrap.slideX }

        property real hoverShift: btnMa.containsMouse ? -12 : 0
        Behavior on hoverShift { NumberAnimation { duration: 150; easing.type: Easing.OutExpo } }

        Item {
            x: 18 + btnWrap.hoverShift
            y: 6
            width: parent.width + 16
            height: 46

            // Offset saturated FeMC pink / emerald back-slab
            Rectangle {
                x: -6
                y: 5
                width: parent.width
                height: parent.height
                color: win.backSlab
                antialiasing: true
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }
            }

            // Solid matte FeMC button body (flips blush-white on hover!)
            Rectangle {
                anchors.fill: parent
                color: btnMa.containsMouse ? win.pillBg : win.fillSolid
                border.color: win.borderCol
                border.width: 2
                clip: true
                antialiasing: true
                Behavior on color { ColorAnimation { duration: 100 } }
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }

                Image {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 3
                    source: AssetsBaseUrl + "search/select_bar_" + win.themeSuffix + ".png"
                    fillMode: Image.Stretch
                    smooth: true
                }
            }

            Row {
                x: 18
                y: 9
                spacing: 10

                Text {
                    text: "\ue737" // Windows/ViewAll glyph
                    font.family: Dat.Colors.fontIcons
                    font.pixelSize: 16
                    color: btnMa.containsMouse ? win.backSlab : win.borderCol
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: "Switch Windows"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    font.italic: true
                    color: btnMa.containsMouse ? win.inkDark : win.inkPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }

                Rectangle {
                    width: 24
                    height: 20
                    radius: 3
                    color: btnMa.containsMouse ? win.backSlab : win.borderCol
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: ActiveWindows.windows.length.toString()
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 11
                        font.weight: Font.Black
                        color: "#FFFFFF"
                    }
                }
            }

            MouseArea {
                id: btnMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Shell.closeDialogueHub();
                    ActiveWindows.refresh();
                    Shell.stepAltTab(1, ActiveWindows.windows.length);
                }
            }
        }
    }
}
