import QtQuick
import QtQuick.Shapes
import "../data" as Dat
import "../widgets" as Wid

// Authentic P3R Tutorial-Screen Q / E Breadcrumb Pathing Bar
// - Top-left diagonal pure-white corner cut slicing behind [<] [Q]
// - Dark-plum pill track holding clickable path segments with active pure-white inverted pill
// - Remembered deeper trail segments remain softly visible so E glides right back down!
// - Clicking empty track or Ctrl+L flips seamlessly into an inline path editor
Item {
    id: ribbon

    property var breadcrumbs: []
    property int activeIndex: 0
    property string currentPath: ""
    property bool editingPath: false
    property bool showHidden: false
    property double loadTimeMs: 0.0
    property int visibleCount: 0

    signal stepBreadcrumb(int delta)
    signal navigatePath(string targetPath)
    signal toggleHiddenRequested()
    signal refreshRequested()
    signal openTerminalRequested()
    signal editCancelled()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property color pillDark: isDh ? "#EB071F17" : (isMakoto ? "#EB071633" : "#EE1C0512")
    readonly property color cyanPop: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color accentPop: Dat.Colors.brightPink

    function beginPathEdit() {
        editingPath = true;
        pathInput.text = currentPath;
        pathInput.forceActiveFocus();
        pathInput.selectAll();
    }

    function cancelPathEdit() {
        editingPath = false;
        editCancelled();
    }

    height: 62
    clip: true

    // 1. Top-Left Diagonal Pure-White Corner Cut (Signature Tutorial Screen Shape!)
    Shape {
        x: 0
        y: 0
        width: 196
        height: ribbon.height
        antialiasing: true
        vendorExtensionsEnabled: false

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: "#FFFFFF"
            startX: 0; startY: 0
            PathLine { x: 184; y: 0 }
            PathLine { x: 124; y: ribbon.height }
            PathLine { x: 0; y: ribbon.height }
            PathLine { x: 0; y: 0 }
        }
    }

    // 2. Main Interactive Row: [<] [Q]  ( Pill Track )  [E] [>]  + Utility Chips
    Row {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 18
        spacing: 10

        // Left Cyan "<" Chevron + Q Keycap
        Item {
            width: 58
            height: 34
            anchors.verticalCenter: parent.verticalCenter

            Row {
                anchors.centerIn: parent
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "◀"
                    font.pixelSize: 15
                    color: ribbon.activeIndex > 0 ? ribbon.cyanPop : "#90A4AE"
                }

                Wid.P3RKeycap {
                    keyText: "Q"
                    capSize: 30
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: ribbon.stepBreadcrumb(-1)
            }
        }

        // Center Dark-Plum Pill Track (Tutorial Breadcrumbs OR Inline Path Input)
        Rectangle {
            id: pillTrack
            width: Math.max(240, parent.width - 58 - 58 - utilRow.width - 36)
            height: 36
            radius: 18
            color: ribbon.editingPath ? "#FFFFFF" : ribbon.pillDark
            border.width: ribbon.editingPath ? 2 : 1
            border.color: ribbon.editingPath ? ribbon.cyanPop : Qt.rgba(1, 1, 1, 0.14)
            anchors.verticalCenter: parent.verticalCenter
            clip: true

            // Click empty background of pill bar to edit path directly!
            MouseArea {
                anchors.fill: parent
                visible: !ribbon.editingPath
                onClicked: ribbon.beginPathEdit()
            }

            // Breadcrumb Pills Flickable
            Flickable {
                id: crumbFlick
                anchors.fill: parent
                anchors.leftMargin: 4
                anchors.rightMargin: 4
                visible: !ribbon.editingPath
                contentWidth: crumbRow.implicitWidth
                contentHeight: height
                flickableDirection: Flickable.HorizontalFlick
                clip: true

                onContentWidthChanged: {
                    if (contentWidth > width) {
                        contentX = Math.max(0, contentWidth - width);
                    } else {
                        contentX = 0;
                    }
                }

                Row {
                    id: crumbRow
                    height: parent.height
                    spacing: 2

                    Repeater {
                        model: ribbon.breadcrumbs
                        delegate: Item {
                            id: crumbItem
                            required property var modelData
                            required property int index

                            readonly property bool isActive: index === ribbon.activeIndex
                            readonly property bool isTrailing: Boolean(modelData.isTrailing)
                            width: Math.max(66, crumbText.implicitWidth + 32)
                            height: pillTrack.height

                            // Active pure-white inverted pill (exact Tutorial "Battle" pill!)
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: 15
                                color: crumbItem.isActive
                                    ? "#FFFFFF"
                                    : (crumbMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")
                            }

                            Text {
                                id: crumbText
                                anchors.centerIn: parent
                                text: crumbItem.modelData.label
                                font.family: Dat.Colors.fontDialogue
                                font.pixelSize: 15
                                font.weight: crumbItem.isActive ? Font.Black : Font.Bold
                                font.italic: crumbItem.isActive
                                color: crumbItem.isActive
                                    ? "#12040C"
                                    : (crumbItem.isTrailing ? Qt.rgba(1, 1, 1, 0.36) : "#FCEAF2")
                                renderType: Text.NativeRendering
                            }

                            // Subtle chevron separator between non-active pills
                            Text {
                                visible: index < ribbon.breadcrumbs.length - 1 && !crumbItem.isActive && (index + 1) !== ribbon.activeIndex
                                anchors.right: parent.right
                                anchors.rightMargin: -3
                                anchors.verticalCenter: parent.verticalCenter
                                text: "›"
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                color: Qt.rgba(1, 1, 1, 0.28)
                            }

                            MouseArea {
                                id: crumbMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!crumbItem.isActive) {
                                        ribbon.navigatePath(crumbItem.modelData.path);
                                    } else {
                                        ribbon.beginPathEdit();
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Inline Path Editor (Ctrl+L)
            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 8
                visible: ribbon.editingPath

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "PATH"
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 10
                    font.weight: Font.Black
                    color: ribbon.accentPop
                }

                TextInput {
                    id: pathInput
                    width: parent.width - 74
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: "#150510"
                    selectionColor: ribbon.accentPop
                    selectedTextColor: "#FFFFFF"
                    clip: true

                    Keys.onReturnPressed: {
                        const resolved = Explorer.resolvePathInput(text);
                        ribbon.editingPath = false;
                        ribbon.navigatePath(resolved);
                    }
                    Keys.onEnterPressed: {
                        const resolved = Explorer.resolvePathInput(text);
                        ribbon.editingPath = false;
                        ribbon.navigatePath(resolved);
                    }
                    Keys.onEscapePressed: ribbon.cancelPathEdit()
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "ESC"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 10
                    font.weight: Font.Black
                    color: "#8B7584"
                }
            }
        }

        // Right E Keycap + Cyan ">" Chevron
        Item {
            width: 58
            height: 34
            anchors.verticalCenter: parent.verticalCenter

            Row {
                anchors.centerIn: parent
                spacing: 6

                Wid.P3RKeycap {
                    keyText: "E"
                    capSize: 30
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "▶"
                    font.pixelSize: 15
                    color: ribbon.cyanPop
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: ribbon.stepBreadcrumb(1)
            }
        }

        // Compact Utility Badges (Speed Readout + Hidden Toggle + Terminal)
        Row {
            id: utilRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Live Win32 Speed Telemetry Pill (Shows ms!)
            Rectangle {
                height: 28
                width: speedLbl.implicitWidth + 16
                color: "#CC12040D"
                border.width: 1
                border.color: Qt.rgba(0, 0.94, 1.0, 0.35)
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    id: speedLbl
                    anchors.centerIn: parent
                    text: ribbon.loadTimeMs > 0
                        ? (ribbon.loadTimeMs.toFixed(1) + " ms · " + ribbon.visibleCount)
                        : (ribbon.visibleCount + " items")
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.Black
                    color: ribbon.cyanPop
                }
            }

            // Hidden Files Toggle
            Rectangle {
                height: 28
                width: 44
                color: ribbon.showHidden ? "#FFFFFF" : "#CC12040D"
                border.width: 1
                border.color: ribbon.showHidden ? ribbon.cyanPop : Qt.rgba(1, 1, 1, 0.18)
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "HID"
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 10
                    font.weight: Font.Black
                    color: ribbon.showHidden ? "#12040C" : "#FCF0F4"
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ribbon.toggleHiddenRequested()
                }
            }

            // Quick Terminal Launch
            Rectangle {
                height: 28
                width: 42
                color: termMa.containsMouse ? "#FFFFFF" : "#CC12040D"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.18)
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: ">_"
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 11
                    font.weight: Font.Black
                    color: termMa.containsMouse ? "#12040C" : "#FCE9A8"
                }

                MouseArea {
                    id: termMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ribbon.openTerminalRequested()
                }
            }
        }
    }
}
