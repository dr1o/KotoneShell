pragma Singleton
import QtQuick

QtObject {
    id: root

    // Dynamic theme flag synced from Shell.darkHourMode in Main.qml
    property bool darkHour: false

    // Core Kotone Shiomi Pink / Dark Hour Emerald Palette
    readonly property color bgObsidian: "#0D0D11"
    readonly property color bgSurface: "#14121B"
    readonly property color bgTile: darkHour ? "#10241D" : "#221420"

    readonly property color primary: darkHour ? "#1DB978" : "#FF4D88"
    readonly property color primaryDeep: darkHour ? "#0E7A4E" : "#D81B5B"
    readonly property color primaryGlow: darkHour ? "#64FFBE" : "#FF85B3"
    // Canonical bright pink matching MAIL badge, Alt+Q SEES ribbon, Walkman blade & Search table
    readonly property color brightPink: darkHour ? "#10B981" : "#FF5D9E"
    readonly property color brightPinkLight: darkHour ? "#34D399" : "#FF6FA9"
    readonly property color accentPop: darkHour ? "#FF4D88" : "#00E5FF"

    readonly property color inkWhite: "#FFFFFF"
    readonly property color inkBlack: "#0D0D11"
    readonly property color inkMuted: "#9A93A4"
    readonly property color inkSubtle: darkHour ? "#75E6B8" : "#FF9BC0"

    // Unified P3R Typography (Plus Jakarta Sans + Official ATLUS P3R Amrys-Medium for dialogue boxes!)
    readonly property string fontDisplay: "Plus Jakarta Sans"
    readonly property string fontUI: "Plus Jakarta Sans"
    readonly property string fontDialogue: "Amrys"
    readonly property string fontMono: "Plus Jakarta Sans"
    readonly property string fontIcons: "Segoe Fluent Icons"
}
