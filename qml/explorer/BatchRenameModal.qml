import QtQuick
import QtQuick.Controls
import "../data" as Dat
import "../widgets" as Wid

// P3R Batch Rename Modal (Ctrl+R or Persona BATCH & SHELL)
// Supports Find/Replace, Regex, Prefix/Suffix, {n} Counter, Case Transforms, & Live Before -> After Diff!
Item {
    id: modal

    property bool open: false
    property bool useRegex: false
    property bool preserveExt: true
    property string caseMode: "keep" // keep, lower, upper, title
    property int counterStart: 1
    property int counterPad: 3

    signal closed()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color accentPop: Dat.Colors.brightPink
    readonly property color cyanPop: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color creamInk: isDh ? "#D8FCEB" : "#FCE9A8"

    function openWithPaths(paths) {
        if (!paths || paths.length === 0) return;
        findField.text = "";
        replaceField.text = "";
        prefixField.text = "";
        suffixField.text = "";
        useRegex = false;
        preserveExt = true;
        caseMode = "keep";
        counterStart = 1;
        counterPad = 3;
        BatchRenamer.setTargets(paths);
        open = true;
        findField.forceActiveFocus();
        Sfx.play("config_open");
    }

    function recompute() {
        BatchRenamer.computePreview(
            findField.text,
            replaceField.text,
            useRegex,
            prefixField.text,
            suffixField.text,
            counterStart,
            counterPad,
            caseMode,
            preserveExt
        );
    }

    function applyRename() {
        const pairs = BatchRenamer.buildRenamePairs();
        if (!pairs || pairs.length === 0) {
            Sfx.play("error");
            return;
        }
        FileOps.executeBatchRename(pairs);
        open = false;
        Sfx.play("confirm_2");
        closed();
    }

    function dismiss() {
        if (!open) return;
        open = false;
        Sfx.play("cancel");
        closed();
    }

    visible: open

    Rectangle {
        anchors.fill: parent
        color: "#B407020A"
        MouseArea { anchors.fill: parent; onClicked: modal.dismiss() }
    }

    Item {
        anchors.centerIn: parent
        width: Math.min(880, parent.width - 80)
        height: Math.min(640, parent.height - 84)

        MouseArea { anchors.fill: parent }

        Rectangle { x: 8; y: 8; width: parent.width; height: parent.height; color: modal.accentPop }

        Rectangle {
            anchors.fill: parent
            color: "#F715040E"
            border.width: 2
            border.color: modal.cyanPop

            Column {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 12

                // Header
                Row {
                    width: parent.width
                    spacing: 12
                    Rectangle {
                        width: 132; height: 28; color: modal.accentPop
                        Text { anchors.centerIn: parent; text: "BATCH RENAME"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 12; font.weight: Font.Black; color: "#FFFFFF" }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: BatchRenamer.changedCount + " will rename · Tokens: {n} counter, {name} stem"
                        font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: modal.creamInk
                    }
                }

                // Controls Grid (Find / Replace / Prefix / Suffix)
                Grid {
                    width: parent.width
                    columns: 2
                    rowSpacing: 8
                    columnSpacing: 12

                    // Find
                    Column {
                        width: (parent.width - 12) * 0.5
                        spacing: 3
                        Text { text: "FIND"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: modal.cyanPop }
                        Rectangle {
                            width: parent.width; height: 32; color: "#FFFFFF"
                            TextInput {
                                id: findField
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Bold; color: "#12040C"
                                onTextEdited: modal.recompute()
                                Keys.onEscapePressed: modal.dismiss()
                            }
                        }
                    }

                    // Replace
                    Column {
                        width: (parent.width - 12) * 0.5
                        spacing: 3
                        Text { text: "REPLACE WITH"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: modal.cyanPop }
                        Rectangle {
                            width: parent.width; height: 32; color: "#FFFFFF"
                            TextInput {
                                id: replaceField
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Bold; color: "#12040C"
                                onTextEdited: modal.recompute()
                                Keys.onEscapePressed: modal.dismiss()
                            }
                        }
                    }

                    // Prefix
                    Column {
                        width: (parent.width - 12) * 0.5
                        spacing: 3
                        Text { text: "PREFIX (e.g. shot_{n}_)"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: modal.cyanPop }
                        Rectangle {
                            width: parent.width; height: 32; color: "#FFFFFF"
                            TextInput {
                                id: prefixField
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Bold; color: "#12040C"
                                onTextEdited: modal.recompute()
                                Keys.onEscapePressed: modal.dismiss()
                            }
                        }
                    }

                    // Suffix
                    Column {
                        width: (parent.width - 12) * 0.5
                        spacing: 3
                        Text { text: "SUFFIX (before extension)"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: modal.cyanPop }
                        Rectangle {
                            width: parent.width; height: 32; color: "#FFFFFF"
                            TextInput {
                                id: suffixField
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Bold; color: "#12040C"
                                onTextEdited: modal.recompute()
                                Keys.onEscapePressed: modal.dismiss()
                            }
                        }
                    }
                }

                // Toggles: Regex / Preserve Ext / Case Pills / Counter Pad
                Row {
                    width: parent.width
                    spacing: 8

                    Rectangle {
                        width: 74; height: 26
                        color: modal.useRegex ? "#FFFFFF" : "#22FFFFFF"
                        border.width: 1; border.color: modal.useRegex ? modal.cyanPop : Qt.rgba(1, 1, 1, 0.2)
                        Text { anchors.centerIn: parent; text: "REGEX"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: modal.useRegex ? "#12040C" : "#FFFFFF" }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { modal.useRegex = !modal.useRegex; Sfx.play("toggle"); modal.recompute(); } }
                    }

                    Rectangle {
                        width: 108; height: 26
                        color: modal.preserveExt ? "#FFFFFF" : "#22FFFFFF"
                        border.width: 1; border.color: modal.preserveExt ? modal.cyanPop : Qt.rgba(1, 1, 1, 0.2)
                        Text { anchors.centerIn: parent; text: "KEEP EXT"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: modal.preserveExt ? "#12040C" : "#FFFFFF" }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { modal.preserveExt = !modal.preserveExt; Sfx.play("toggle"); modal.recompute(); } }
                    }

                    Repeater {
                        model: [
                            { id: "keep",  lbl: "CASE: KEEP" },
                            { id: "lower", lbl: "lower" },
                            { id: "upper", lbl: "UPPER" },
                            { id: "title", lbl: "Title" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool act: modal.caseMode === modelData.id
                            width: Math.max(58, cmLbl.implicitWidth + 16)
                            height: 26
                            color: act ? modal.accentPop : "#22FFFFFF"
                            border.width: 1; border.color: act ? modal.cyanPop : Qt.rgba(1, 1, 1, 0.16)
                            Text { id: cmLbl; anchors.centerIn: parent; text: modelData.lbl; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: "#FFFFFF" }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { modal.caseMode = modelData.id; Sfx.play("toggle"); modal.recompute(); } }
                        }
                    }
                }

                // Error / Conflict Warning Banner
                Text {
                    visible: BatchRenamer.regexError !== "" || BatchRenamer.conflictCount > 0
                    text: BatchRenamer.regexError !== ""
                        ? ("REGEX ERROR: " + BatchRenamer.regexError)
                        : ("WARNING: " + BatchRenamer.conflictCount + " duplicate destination name collision(s) detected!")
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 11
                    font.weight: Font.Black
                    color: "#FF4D6D"
                }

                // Live Before -> After Preview Table
                Rectangle {
                    width: parent.width
                    height: Math.max(160, parent.height - 296)
                    color: "#90090208"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.16)
                    clip: true

                    ListView {
                        anchors.fill: parent
                        anchors.margins: 8
                        model: BatchRenamer.previewRows
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Row {
                            required property var modelData
                            width: ListView.view.width
                            height: 28
                            spacing: 10

                            Text {
                                width: parent.width * 0.46
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideMiddle
                                text: modelData.oldName
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 12
                                color: Qt.rgba(1, 1, 1, 0.65)
                            }
                            Text {
                                width: 22
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignHCenter
                                text: "→"
                                font.pixelSize: 13
                                font.weight: Font.Black
                                color: modelData.conflict ? "#FF4D6D" : (modelData.changed ? modal.cyanPop : "#555")
                            }
                            Text {
                                width: parent.width * 0.46
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideMiddle
                                text: modelData.newName
                                font.family: Dat.Colors.fontDialogue
                                font.pixelSize: 13
                                font.weight: modelData.changed ? Font.Black : Font.Normal
                                color: modelData.conflict ? "#FF4D6D" : (modelData.changed ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45))
                            }
                        }
                    }
                }

                // Bottom Action Buttons
                Row {
                    anchors.right: parent.right
                    spacing: 10

                    Rectangle {
                        width: 108; height: 34
                        color: canMa.containsMouse ? "#FFFFFF" : "#26FFFFFF"
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.25)
                        Text { anchors.centerIn: parent; text: "CANCEL [ESC]"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 11; font.weight: Font.Black; color: canMa.containsMouse ? "#12040C" : "#FFFFFF" }
                        MouseArea { id: canMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: modal.dismiss() }
                    }

                    Rectangle {
                        readonly property bool canApply: BatchRenamer.changedCount > 0 && BatchRenamer.conflictCount === 0 && BatchRenamer.regexError === ""
                        width: 164; height: 34
                        opacity: canApply ? 1.0 : 0.4
                        color: apMa.containsMouse && canApply ? "#FFFFFF" : modal.accentPop
                        border.width: 1; border.color: modal.cyanPop
                        Text { anchors.centerIn: parent; text: "APPLY (" + BatchRenamer.changedCount + ") · UNDOABLE"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: apMa.containsMouse && parent.canApply ? "#12040C" : "#FFFFFF" }
                        MouseArea { id: apMa; anchors.fill: parent; hoverEnabled: true; cursorShape: parent.canApply ? Qt.PointingHandCursor : Qt.ForbiddenCursor; onClicked: if (parent.canApply) modal.applyRename() }
                    }
                }
            }
        }
    }
}
