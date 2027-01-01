pragma Singleton
import QtQuick

QtObject {
    id: root

    // Dynamic theme flags synced from Shell in Main.qml
    property bool darkHour: false
    property bool makoto: false
    readonly property string themeSuffix: darkHour ? "dh" : (makoto ? "blue" : "pink")

    // Core Kotone Shiomi Pink / Makoto Yuki Electric Blue / Dark Hour Emerald Palette
    readonly property color bgObsidian: "#0D0D11"
    readonly property color bgSurface: "#14121B"
    readonly property color bgTile: darkHour ? "#10241D" : (makoto ? "#0B1B36" : "#221420")

    readonly property color primary: darkHour ? "#1DB978" : (makoto ? "#1E90FF" : "#FF4D88")
    readonly property color primaryDeep: darkHour ? "#0E7A4E" : (makoto ? "#005CE6" : "#D81B5B")
    readonly property color primaryGlow: darkHour ? "#64FFBE" : (makoto ? "#66C7FF" : "#FF85B3")
    // Canonical bright accent matching MAIL badge, Alt+Q SEES ribbon, Walkman blade & Search table
    readonly property color brightPink: darkHour ? "#10B981" : (makoto ? "#1488FF" : "#FF5D9E")
    readonly property color brightPinkLight: darkHour ? "#34D399" : (makoto ? "#4EB5FF" : "#FF6FA9")
    readonly property color accentPop: darkHour ? "#FF4D88" : (makoto ? "#00F0FF" : "#00E5FF")

    readonly property color inkWhite: "#FFFFFF"
    readonly property color inkBlack: "#0D0D11"
    readonly property color inkMuted: "#9A93A4"
    readonly property color inkSubtle: darkHour ? "#75E6B8" : (makoto ? "#8FD4FF" : "#FF9BC0")

    // Unified P3R Typography (Plus Jakarta Sans + Official ATLUS P3R Amrys-Medium for dialogue boxes!)
    readonly property string fontDisplay: "Plus Jakarta Sans"
    readonly property string fontUI: "Plus Jakarta Sans"
    readonly property string fontDialogue: "Amrys"
    readonly property string fontMono: "Plus Jakarta Sans"
    readonly property string fontIcons: "Segoe Fluent Icons"
}
