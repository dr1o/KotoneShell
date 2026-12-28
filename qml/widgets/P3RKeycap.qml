import QtQuick
import "../data" as Dat

// Authentic P3R PC Keycap Badge (sharp zero-radius dark plum/black cap + crisp white inner border)
Item {
    id: cap

    property string keyText: "Q"
    property int capSize: 28
    property int fontSize: Math.round(capSize * 0.58)
    property bool inverted: false

    implicitWidth: Math.max(capSize, lbl.implicitWidth + 12)
    implicitHeight: capSize
    width: implicitWidth
    height: implicitHeight

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color outerBg: inverted ? "#FFFFFF" : (isDh ? "#081C15" : "#18040E")
    readonly property color innerBorder: inverted ? (isDh ? "#081C15" : "#18040E") : "#FFFFFF"
    readonly property color inkCol: inverted ? (isDh ? "#081C15" : "#18040E") : "#FFFFFF"

    // Outer sharp cap frame
    Rectangle {
        anchors.fill: parent
        color: cap.outerBg
        radius: 2
        antialiasing: true

        // Crisp inner white border frame
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: "transparent"
            border.color: cap.innerBorder
            border.width: 1.5
            radius: 1
            antialiasing: true
        }
    }

    Text {
        id: lbl
        anchors.centerIn: parent
        text: cap.keyText
        font.family: Dat.Colors.fontUI
        font.pixelSize: cap.fontSize
        font.weight: Font.Black
        color: cap.inkCol
    }
}
