import QtQuick
import QtQuick.Shapes
import KotoneExplorer 1.0
import "../data" as Dat
import "../widgets" as Wid

// Authentic P3R Battle Persona Summoning Action Overlay (Matches Image 4!)
// - Triggered by F / Right-Click / Shift+F10
// - Left: 60 FPS Kotone Evoker Summon (persona_summon) + 144 FPS Evoker Flip (persona_flip) on Q/E!
// - Giant jagged crimson-pink diagonal polygon + tilted black PERSONA watermark behind skill list
// - Top [<] [Q] [Cyan Tarot Card] Action Persona [E] [>] switches between CORE / TOOLS / BATCH & SHELL
// - Each action renders with geometric badge left + black angled shortcut pill right (like 3 SP / 8 SP)
// - [Info] badge explains exact action on current selection
Item {
    id: overlay

    property bool open: false
    property var targetPaths: []
    property string currentDir: ""
    property string otherPaneDir: ""
    property bool hasOtherPane: false
    property bool primaryIsDir: false
    property bool primaryIsArchive: false
    property bool isPinned: false
    property bool hasClipboard: false
    property int personaIdx: 0  // 0 = ORPHEUS (CORE), 1 = THANATOS (TOOLS), 2 = MESSIAH (BATCH & SHELL)
    property int skillIdx: 0
    property real enterT: 0.0
    property real cardSpin: 0.0

    signal closed()
    signal actionTriggered(string actionId)

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property color slashFill: isDh ? "#0E8E63" : (isMakoto ? "#1064D8" : "#D41958")
    readonly property color slashDeep: isDh ? "#074D36" : (isMakoto ? "#083072" : "#8F0E3E")
    readonly property color cyanPop: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color creamInk: isDh ? "#D8FCEB" : (isMakoto ? "#DCEEFF" : "#FCE9A8")

    readonly property int countSel: targetPaths ? targetPaths.length : 0
    readonly property string subjectLabel: countSel > 1
        ? (countSel + " selected items")
        : (countSel === 1 ? targetPaths[0].split("\\").pop() : "current folder")

    readonly property var personaNames: ["Orpheus · Core", "Thanatos · Tools", "Messiah · Batch & Shell"]

    readonly property var activeSkills: {
        if (personaIdx === 0) {
            let list = [
                { id: "open",       label: "Open",             cost: "ENTER", badge: "#00D8FF", enabled: countSel >= 1,
                  info: "Open " + subjectLabel + " with its default handler or enter folder." },
                { id: "open_tab",   label: "Open in New Tab",  cost: "MID",   badge: "#FF5D9E", enabled: primaryIsDir && countSel === 1,
                  info: "Launch " + subjectLabel + " in a brand-new KotoneExplorer tab." },
                { id: "copy",       label: "Copy",             cost: "C+C",   badge: "#10B981", enabled: countSel >= 1,
                  info: "Copy " + subjectLabel + " to Windows clipboard (works across Explorer & OS apps)." },
                { id: "cut",        label: "Cut",              cost: "C+X",   badge: "#F59E0B", enabled: countSel >= 1,
                  info: "Cut " + subjectLabel + " to move on next Paste (Ctrl+V)." },
                { id: "paste",      label: "Paste Here",       cost: "C+V",   badge: "#00D8FF", enabled: hasClipboard && currentDir !== "",
                  info: "Paste clipboard files asynchronously into " + currentDir + "." },
                { id: "duplicate",  label: "Duplicate",        cost: "DUP",   badge: "#A855F7", enabled: countSel >= 1,
                  info: "Create numbered duplicate copies of " + subjectLabel + " in this folder." },
                { id: "rename",     label: "Rename",           cost: "F2",    badge: "#38BDF8", enabled: countSel === 1,
                  info: "Rename " + subjectLabel + " inline (reversible with Ctrl+Z)." },
                { id: "new_folder", label: "New Folder",       cost: "NEW",   badge: "#22C55E", enabled: currentDir !== "",
                  info: "Create a brand-new subfolder inside " + currentDir + "." },
                { id: "recycle",    label: "Send to Recycle",  cost: "DEL",   badge: "#FB7185", enabled: countSel >= 1,
                  info: "Move " + subjectLabel + " safely to the Windows Recycle Bin." },
                { id: "shred",      label: "Permanent Delete", cost: "S+DEL", badge: "#EF4444", enabled: countSel >= 1,
                  info: "Permanently erase " + subjectLabel + " bypassing the Recycle Bin!" }
            ];
            return list;
        }
        if (personaIdx === 1) {
            let list = [
                { id: "copy_other", label: "Copy → Other Pane", cost: "F5",    badge: "#00D8FF", enabled: hasOtherPane && countSel >= 1 && otherPaneDir !== "",
                  info: hasOtherPane ? ("Copy " + subjectLabel + " directly into " + otherPaneDir + ".") : "Open Split View (F3) to transfer directly to another pane." },
                { id: "move_other", label: "Move → Other Pane", cost: "F6",    badge: "#F59E0B", enabled: hasOtherPane && countSel >= 1 && otherPaneDir !== "",
                  info: hasOtherPane ? ("Move " + subjectLabel + " directly into " + otherPaneDir + ".") : "Open Split View (F3) to move directly to another pane." },
                { id: "zip",        label: "Compress to ZIP",   cost: "ZIP",   badge: "#F97316", enabled: countSel >= 1,
                  info: "Pack " + subjectLabel + " into a standard .zip archive in the background." },
                { id: "extract",    label: "Extract Archive",   cost: "UNZIP", badge: "#10B981", enabled: primaryIsArchive && countSel === 1,
                  info: "Extract archive contents cleanly into a dedicated folder here." },
                { id: "terminal",   label: "Open in Terminal",  cost: "WT",    badge: "#38BDF8", enabled: currentDir !== "",
                  info: "Launch Windows Terminal directly inside " + (primaryIsDir && countSel === 1 ? targetPaths[0] : currentDir) + "." },
                { id: "vscode",     label: "Open in VS Code",   cost: "CODE",  badge: "#60A5FA", enabled: countSel >= 1 || currentDir !== "",
                  info: "Open " + subjectLabel + " inside Visual Studio Code." },
                { id: "copy_path",  label: "Copy Full Path",    cost: "PATH",  badge: "#C084FC", enabled: countSel >= 1 || currentDir !== "",
                  info: "Copy the exact full filesystem path(s) to clipboard." },
                { id: "deep_stats", label: "Inspect Deep STATS",cost: "I",     badge: "#FF5D9E", enabled: countSel >= 1,
                  info: "Open the P3R STATS Shard Kotone screen with subfolder size bars & SHA-256 hash." }
            ];
            return list;
        }
        return [
            { id: "batch_rename", label: "Batch Rename",              cost: "C+R",   badge: "#00D8FF", enabled: countSel >= 1,
              info: "Open P3R Batch Rename with Regex, Prefix/Suffix, Counters {n}, and live diff preview." },
            { id: "toggle_pin",   label: isPinned ? "Unpin Quick Access" : "Pin to Quick Access", cost: "PIN", badge: "#FF5D9E", enabled: primaryIsDir && countSel === 1,
              info: isPinned ? "Remove this folder from your S.E.E.S. Quick Access deck." : "Pin this folder to your S.E.E.S. This PC & quick jump rail." },
            { id: "properties",   label: "Windows Properties",        cost: "A+ENT", badge: "#10B981", enabled: countSel >= 1,
              info: "Open native Windows file properties & security permissions dialog." },
            { id: "open_with",    label: "Open With...",              cost: "APP",   badge: "#F59E0B", enabled: countSel === 1 && !primaryIsDir,
              info: "Choose another installed Windows app to open " + subjectLabel + "." },
            { id: "native_menu",  label: "Classic Windows Menu",      cost: "SHELL", badge: "#A855F7", enabled: countSel >= 1,
              info: "Summon the native Windows IContextMenu (7-Zip, Git, PowerToys, Defender, etc.)." },
            { id: "new_window",   label: "Open in New Window",        cost: "C+N",   badge: "#38BDF8", enabled: true,
              info: "Spawn another independent KotoneExplorer window at this location." }
        ];
    }

    readonly property var currentSkill: (skillIdx >= 0 && skillIdx < activeSkills.length) ? activeSkills[skillIdx] : null

    function summon(paths, dir, otherDir, splitActive, isDirFlag, isArcFlag, pinnedFlag) {
        targetPaths = paths || [];
        currentDir = dir || "";
        otherPaneDir = otherDir || "";
        hasOtherPane = Boolean(splitActive);
        primaryIsDir = Boolean(isDirFlag);
        primaryIsArchive = Boolean(isArcFlag);
        isPinned = Boolean(pinnedFlag);
        hasClipboard = FileOps.hasClipboardFiles;
        personaIdx = 0;
        skillIdx = 0;
        open = true;
        enterAnim.restart();
        evokerPlayer.clipName = "persona_summon";
        evokerPlayer.restart();
        Sfx.play("alttab_open");
    }

    function dismiss() {
        if (!open) return;
        open = false;
        Sfx.play("cancel");
        closed();
    }

    function switchPersona(delta) {
        personaIdx = (personaIdx + delta + personaNames.length) % personaNames.length;
        skillIdx = 0;
        // Trigger your 144 FPS Evoker flip animation seamlessly returning to 60 FPS persona_summon!
        evokerPlayer.triggerOneshot("persona_flip", "persona_summon");
        cardSpinAnim.restart();
        Sfx.play("cursor_shop");
    }

    function moveSkill(delta) {
        const len = activeSkills.length;
        if (len <= 0) return;
        skillIdx = (skillIdx + delta + len) % len;
        Sfx.play("cursor_menu");
    }

    function executeCurrent() {
        const sk = currentSkill;
        if (!sk || !sk.enabled) {
            Sfx.play("error");
            return;
        }
        const id = sk.id;
        open = false;
        Sfx.play("confirm_2");
        actionTriggered(id);
    }

    function handleKey(event) {
        if (!open) return false;
        if (event.key === Qt.Key_Q) { switchPersona(-1); return true; }
        if (event.key === Qt.Key_E) { switchPersona(1); return true; }
        if (event.key === Qt.Key_Down || event.key === Qt.Key_S) { moveSkill(1); return true; }
        if (event.key === Qt.Key_Up || event.key === Qt.Key_W) { moveSkill(-1); return true; }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_F) { executeCurrent(); return true; }
        if (event.key === Qt.Key_Escape || event.key === Qt.Key_C) { dismiss(); return true; }
        return true; // Consume all other keys while summoned
    }

    visible: open || enterT > 0.01
    opacity: open ? 1.0 : 0.0

    NumberAnimation {
        id: enterAnim
        target: overlay
        property: "enterT"
        from: 0.0
        to: 1.0
        duration: Dat.Motion.ms(190)
        easing.type: Easing.OutQuint
    }

    NumberAnimation {
        id: cardSpinAnim
        target: overlay
        property: "cardSpin"
        from: -26
        to: 0
        duration: Dat.Motion.ms(220)
        easing.type: Easing.OutQuint
    }

    // Dimmed Backdrop (Click outside to dismiss!)
    Rectangle {
        anchors.fill: parent
        color: "#A607020A"
        MouseArea {
            anchors.fill: parent
            onClicked: overlay.dismiss()
        }
    }

    // =========================================================================
    // 1. GIANT JAGGED CRIMSON-PINK DIAGONAL SLASH POLYGON (Exact Image 4!)
    // =========================================================================
    Item {
        id: slashStage
        anchors.fill: parent
        transform: Translate { x: -(1.0 - overlay.enterT) * 260 }

        // Deep Back Crimson Shadow Polygon
        Shape {
            anchors.fill: parent
            antialiasing: true
            vendorExtensionsEnabled: false
            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"; fillColor: overlay.slashDeep
                startX: 0; startY: 0
                PathLine { x: overlay.width * 0.67; y: 0 }
                PathLine { x: overlay.width * 0.86; y: overlay.height * 0.44 }
                PathLine { x: overlay.width * 0.47; y: overlay.height }
                PathLine { x: 0; y: overlay.height }
                PathLine { x: 0; y: 0 }
            }
        }

        // Front Saturated FeMC Crimson-Pink Polygon
        Shape {
            anchors.fill: parent
            antialiasing: true
            vendorExtensionsEnabled: false
            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"; fillColor: overlay.slashFill
                startX: 0; startY: 0
                PathLine { x: overlay.width * 0.63; y: 0 }
                PathLine { x: overlay.width * 0.82; y: overlay.height * 0.42 }
                PathLine { x: overlay.width * 0.43; y: overlay.height }
                PathLine { x: 0; y: overlay.height }
                PathLine { x: 0; y: 0 }
            }
        }

        // Giant Black Tilted "PERSONA" Structural Watermark Band behind Skill List!
        Item {
            x: overlay.width * 0.16
            y: overlay.height * 0.34
            width: overlay.width * 0.72
            height: 220
            rotation: -14
            clip: true

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "PERSONA"
                font.family: Dat.Colors.fontDisplay
                font.pixelSize: 168
                font.weight: Font.Black
                font.letterSpacing: -8
                color: "#E8090207"
                renderType: Text.NativeRendering
            }
        }

        // Dynamic Pink/Cyan Energy Streaks behind Kotone's Evoker Silhouette
        Rectangle {
            x: overlay.width * 0.04
            y: overlay.height * 0.18
            width: 260
            height: 260
            radius: 130
            color: Qt.rgba(1.0, 0.28, 0.58, 0.32)
        }
        Rectangle {
            x: overlay.width * 0.12
            y: overlay.height * 0.28
            width: 190
            height: 190
            radius: 95
            color: Qt.rgba(overlay.cyanPop.r, overlay.cyanPop.g, overlay.cyanPop.b, 0.16)
        }

        // =====================================================================
        // 2. LEFT: 60 FPS KOTONE EVOKER + 144 FPS EVOKER FLIP ON Q/E!!
        // =====================================================================
        KotoneLoopPlayer {
            id: evokerPlayer
            clipName: "persona_summon"
            playing: overlay.open && overlay.visible
            fillMode: KotoneLoopPlayer.AlignBottomFit
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -14
            width: Math.max(300, Math.min(440, Math.round(overlay.width * 0.31)))
            height: Math.round(overlay.height * 0.86)
            z: 4
        }

        // =====================================================================
        // 3. TOP SKEWED PERSONA SWITCHER BAR: [<] [Q] [Tarot] Name [E] [>]
        // =====================================================================
        Item {
            id: personaBar
            x: 24
            y: 26
            width: Math.min(680, overlay.width * 0.62)
            height: 64
            z: 10

            // Skewed White Ribbon Plate
            Shape {
                anchors.fill: parent
                antialiasing: true
                vendorExtensionsEnabled: false
                ShapePath {
                    strokeWidth: 0; strokeColor: "transparent"; fillColor: "#FFFFFF"
                    startX: 28; startY: 8
                    PathLine { x: personaBar.width - 14; y: 8 }
                    PathLine { x: personaBar.width - 34; y: personaBar.height - 6 }
                    PathLine { x: 8; y: personaBar.height - 6 }
                    PathLine { x: 28; y: 8 }
                }
            }

            // Bottom Hot-Pink Shadow Trim
            Rectangle {
                x: 12; y: personaBar.height - 6
                width: personaBar.width - 48
                height: 4
                color: overlay.cyanPop
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 22
                spacing: 12

                // [<] [Q]
                Item {
                    width: 64; height: 42; anchors.verticalCenter: parent.verticalCenter
                    Row {
                        anchors.centerIn: parent; spacing: 6
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "◀"; font.pixelSize: 16; color: "#12040C" }
                        Wid.P3RKeycap { keyText: "Q"; capSize: 34; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: overlay.switchPersona(-1) }
                }

                // Floating Electric-Cyan Persona Tarot Card Icon (Flashes/Tilts on Q/E!)
                Item {
                    width: 44; height: 54; anchors.verticalCenter: parent.verticalCenter
                    rotation: -20 + overlay.cardSpin

                    Rectangle {
                        anchors.centerIn: parent
                        width: 34; height: 48
                        color: "#0A66C2"
                        border.width: 2
                        border.color: overlay.cyanPop
                        Rectangle {
                            anchors.fill: parent; anchors.margins: 4
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: "#6CF4FF" }
                                GradientStop { position: 0.5; color: "#00B8FF" }
                                GradientStop { position: 1.0; color: "#004B9E" }
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: overlay.personaIdx === 0 ? "I" : (overlay.personaIdx === 1 ? "XIII" : "XX")
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 11
                            font.weight: Font.Black
                            color: "#FFFFFF"
                        }
                    }
                }

                // Active Persona Name + Target Count
                Column {
                    width: Math.max(180, parent.width - 64 - 44 - 64 - 56)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: overlay.personaNames[overlay.personaIdx]
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 22
                        font.weight: Font.Black
                        font.italic: true
                        color: "#12040C"
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: "TARGET: " + overlay.subjectLabel
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: overlay.slashDeep
                    }
                }

                // [E] [>]
                Item {
                    width: 64; height: 42; anchors.verticalCenter: parent.verticalCenter
                    Row {
                        anchors.centerIn: parent; spacing: 6
                        Wid.P3RKeycap { keyText: "E"; capSize: 34; anchors.verticalCenter: parent.verticalCenter }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "▶"; font.pixelSize: 16; color: overlay.cyanPop }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: overlay.switchPersona(1) }
                }
            }
        }

        // =====================================================================
        // 4. SKILL / ACTION LIST BESIDE KOTONE + [Info] DESCRIPTION BOX
        // =====================================================================
        Column {
            id: skillCol
            x: Math.max(320, Math.round(overlay.width * 0.285))
            y: 112
            width: Math.min(540, overlay.width - x - 42)
            spacing: 16
            z: 8

            // Skill Rows
            Item {
                width: parent.width
                height: Math.min(overlay.height - 290, overlay.activeSkills.length * 40)

                // Fast Moving Active White Bar + Cyan Top Border (Exact Image 4 "Sukukaja" Bar!)
                Rectangle {
                    id: activeSkillBg
                    width: parent.width
                    height: 38
                    radius: 3
                    y: overlay.skillIdx * 40
                    color: "#FFFFFF"
                    Behavior on y { NumberAnimation { duration: Dat.Motion.ms(85); easing.type: Easing.OutQuint } }

                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 5
                        color: overlay.cyanPop
                    }
                }

                Column {
                    width: parent.width
                    spacing: 2

                    Repeater {
                        model: overlay.activeSkills
                        delegate: Item {
                            id: skRow
                            required property var modelData
                            required property int index
                            readonly property bool isAct: index === overlay.skillIdx
                            readonly property bool isEn: Boolean(modelData.enabled)

                            width: skillCol.width
                            height: 38
                            opacity: isEn ? 1.0 : 0.42

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 12

                                // Geometric Skill Icon Badge (Left)
                                Rectangle {
                                    width: 44
                                    height: 20
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: skRow.isAct ? "#12040C" : "#D40D040A"
                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        width: 14
                                        color: skRow.modelData.badge
                                    }
                                    Rectangle {
                                        anchors.right: parent.right
                                        anchors.rightMargin: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 14; height: 4
                                        color: skRow.isAct ? overlay.cyanPop : "#FFFFFF"
                                    }
                                }

                                // Skill / Command Name
                                Text {
                                    width: parent.width - 44 - 78 - 28
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: skRow.modelData.label
                                    font.family: Dat.Colors.fontDialogue
                                    font.pixelSize: 18
                                    font.weight: skRow.isAct ? Font.Black : Font.Bold
                                    color: skRow.isAct ? "#12040C" : overlay.creamInk
                                    renderType: Text.NativeRendering
                                }

                                // Black Angled Shortcut Cost Pill (Exact Image 4 "8 SP" Pill!)
                                Rectangle {
                                    width: 72
                                    height: 24
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: "#11040B"
                                    border.width: skRow.isAct ? 1 : 0
                                    border.color: overlay.cyanPop

                                    Text {
                                        anchors.centerIn: parent
                                        text: skRow.modelData.cost
                                        font.family: Dat.Colors.fontDisplay
                                        font.pixelSize: 11
                                        font.weight: Font.Black
                                        font.italic: true
                                        color: "#FFE14D"
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: skRow.isEn ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                                onEntered: {
                                    if (overlay.skillIdx !== skRow.index) {
                                        overlay.skillIdx = skRow.index;
                                        Sfx.play("cursor_menu");
                                    }
                                }
                                onClicked: {
                                    overlay.skillIdx = skRow.index;
                                    overlay.executeCurrent();
                                }
                            }
                        }
                    }
                }
            }

            // [Info] Pill + Live Description Strip right over the PERSONA watermark (Exact Image 4!)
            Row {
                width: parent.width
                spacing: 12

                Rectangle {
                    width: 48
                    height: 22
                    radius: 11
                    color: "#D80A0308"
                    border.width: 1.5
                    border.color: overlay.creamInk
                    Text {
                        anchors.centerIn: parent
                        text: "Info"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 11
                        font.weight: Font.Black
                        color: overlay.creamInk
                    }
                }

                Text {
                    width: parent.width - 64
                    wrapMode: Text.WordWrap
                    text: overlay.currentSkill ? overlay.currentSkill.info : ""
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: "#FFFFFF"
                    renderType: Text.NativeRendering
                }
            }
        }

        // Bottom-Left Prompt Guide (Exact Image 4 "Which skill will you use?")
        Column {
            anchors.left: parent.left
            anchors.leftMargin: 32
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 22
            spacing: 6
            z: 10

            Text {
                text: "Which skill will you use?"
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 18
                font.weight: Font.Black
                font.italic: true
                color: "#FFFFFF"
            }

            Row {
                spacing: 14
                Row {
                    spacing: 5
                    Wid.P3RKeycap { keyText: "Q"; capSize: 22 }
                    Wid.P3RKeycap { keyText: "E"; capSize: 22 }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Switch Persona"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
                }
                Row {
                    spacing: 5
                    Wid.P3RKeycap { keyText: "F"; capSize: 22 }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Confirm"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
                }
                Row {
                    spacing: 5
                    Wid.P3RKeycap { keyText: "C"; capSize: 22 }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Back"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
                }
            }
        }
    }
}
