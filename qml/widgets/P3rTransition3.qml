import QtQuick
import "../data" as Dat

// Faithful Kotone Pink port of Persona-Quickshell's P3rTransition3:
// 3-layer fast wipe-in -> square-to-bubble rising exit reveal.
Item {
    id: root
    anchors.fill: parent
    visible: false
    z: 999

    signal peaked
    signal finished

    readonly property var bandColors: Dat.Colors.darkHour
        ? ["#061812", "#0E7A4E", "#1DB978"]
        : ["#1B0814", "#D81B5B", "#FF4D88"]

    function play() {
        safetyTimer.stop();
        finishTimer.stop();
        startDelay.stop();
        root.visible = true;
        blocksContainer.visible = true;
        blocksContainer.opacity = 1;
        bubbleField.visible = false;
        blockRepeater.resetAll();
        startDelay.start();
    }

    function abort() {
        startDelay.stop();
        finishTimer.stop();
        safetyTimer.stop();
        root.visible = false;
    }

    Timer {
        id: startDelay
        interval: 35
        repeat: false
        onTriggered: {
            bubbleField.generate();
            blockRepeater.restartAll();
        }
    }

    Timer {
        id: finishTimer
        interval: 1500
        repeat: false
        onTriggered: {
            safetyTimer.stop();
            root.visible = false;
            root.finished();
        }
    }

    Timer {
        id: safetyTimer
        interval: 3200
        repeat: false
        onTriggered: {
            finishTimer.stop();
            root.visible = false;
            root.finished();
        }
    }

    Item {
        id: blocksContainer
        anchors.fill: parent
        z: 1

        Repeater {
            id: blockRepeater
            model: [
                { colorIndex: 0, delay: 0 },
                { colorIndex: 1, delay: 85 },
                { colorIndex: 2, delay: 170 }
            ]

            function resetAll() {
                for (var i = 0; i < count; i++) {
                    var item = itemAt(i);
                    if (item) item.resetAnim();
                }
            }

            function restartAll() {
                for (var i = 0; i < count; i++) {
                    var item = itemAt(i);
                    if (item) item.startAnim();
                }
            }

            Item {
                id: blockItem
                required property var modelData
                required property int index
                anchors.fill: parent
                z: 999 - index

                function resetAnim() {
                    blockAnim.stop();
                    blockScale.xScale = 0;
                }

                function startAnim() {
                    blockScale.xScale = 0;
                    blockAnim.restart();
                }

                Rectangle {
                    id: block
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    width: parent.width
                    color: root.bandColors[blockItem.modelData.colorIndex]
                    transformOrigin: Item.Left
                    transform: Scale {
                        id: blockScale
                        xScale: 0
                    }
                }

                SequentialAnimation {
                    id: blockAnim
                    running: false
                    PauseAnimation {
                        duration: blockItem.modelData.delay
                    }
                    NumberAnimation {
                        target: blockScale
                        property: "xScale"
                        from: 0
                        to: 1
                        duration: 310
                        easing.type: Easing.InOutQuart
                    }
                    PauseAnimation {
                        duration: 75
                    }
                    ScriptAction {
                        script: {
                            if (blockItem.index === 2) {
                                handoff.startBubbles();
                            }
                        }
                    }
                }
            }
        }
    }

    Item {
        id: bubbleField
        anchors.fill: parent
        z: 10
        visible: false

        property var bubbles: []
        property int maxDuration: 1300

        function generate() {
            var w = root.width;
            var h = root.height;
            if (w <= 0 || h <= 0) {
                bubbles = [];
                return;
            }
            var cell = Math.max(85, Math.round(Math.min(w, h) / 8));
            var cols = Math.max(6, Math.ceil(w / cell));
            var rows = Math.max(5, Math.ceil(h / cell));
            var cw = w / cols;
            var ch = h / rows;
            var arr = [];
            var maxTotal = 0;
            var colStep = 14;
            for (var r = 0; r < rows; r++) {
                for (var c = 0; c < cols; c++) {
                    var size = Math.max(cw, ch) * (1.25 + Math.random() * 0.22);
                    var cx = c * cw + cw / 2 + (Math.random() - 0.5) * cw * 0.3;
                    var cy = r * ch + ch / 2 + (Math.random() - 0.5) * ch * 0.3;
                    var rise = 380 + Math.random() * 240;
                    var delay = (cols - 1 - c) * colStep + Math.random() * 35;
                    var drift = (Math.random() - 0.5) * cw * 1.05;
                    var colIdx = Math.floor(Math.random() * root.bandColors.length);
                    arr.push({
                        homeX: cx - size / 2,
                        homeY: cy - size / 2,
                        size: size,
                        rise: rise,
                        delay: delay,
                        drift: drift,
                        colorIndex: colIdx
                    });
                    if (delay + rise > maxTotal) maxTotal = delay + rise;
                }
            }
            maxDuration = Math.round(maxTotal);
            bubbles = arr;
        }

        function startAll() {
            for (var i = 0; i < bubbleRepeater.count; i++) {
                var item = bubbleRepeater.itemAt(i);
                if (item) item.startAnim();
            }
        }

        Repeater {
            id: bubbleRepeater
            model: bubbleField.bubbles

            Item {
                id: bubble
                required property var modelData
                required property int index
                x: modelData.homeX
                y: modelData.homeY
                width: modelData.size
                height: modelData.size
                opacity: 1

                Rectangle {
                    id: bubbleBg
                    anchors.fill: parent
                    radius: 0
                    color: root.bandColors[0]

                    // Specular gloss fades in as square morphs into bubble
                    Rectangle {
                        width: parent.width * 0.30
                        height: parent.height * 0.30
                        radius: width / 2
                        x: parent.width * 0.18
                        y: parent.height * 0.16
                        color: "#ffffff"
                        opacity: parent.width > 0 ? 0.28 * (bubbleBg.radius / (parent.width / 2)) : 0
                    }
                }

                function startAnim() {
                    bubble.x = bubble.modelData.homeX;
                    bubble.y = bubble.modelData.homeY;
                    bubble.opacity = 1;
                    bubbleBg.radius = 0;
                    bubbleBg.color = root.bandColors[0];
                    bubbleAnim.restart();
                }

                SequentialAnimation {
                    id: bubbleAnim
                    running: false
                    PauseAnimation {
                        duration: bubble.modelData.delay
                    }
                    ParallelAnimation {
                        NumberAnimation {
                            target: bubbleBg
                            property: "radius"
                            from: 0
                            to: bubble.modelData.size / 2
                            duration: 280
                            easing.type: Easing.OutQuad
                        }
                        ColorAnimation {
                            target: bubbleBg
                            property: "color"
                            from: root.bandColors[0]
                            to: root.bandColors[bubble.modelData.colorIndex]
                            duration: 300
                            easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: bubble
                            property: "y"
                            from: bubble.modelData.homeY
                            to: -bubble.modelData.size * 2
                            duration: bubble.modelData.rise
                            easing.type: Easing.InCubic
                        }
                        NumberAnimation {
                            target: bubble
                            property: "x"
                            from: bubble.modelData.homeX
                            to: bubble.modelData.homeX + bubble.modelData.drift
                            duration: bubble.modelData.rise
                            easing.type: Easing.InOutSine
                        }
                        SequentialAnimation {
                            PauseAnimation {
                                duration: bubble.modelData.rise * 0.48
                            }
                            NumberAnimation {
                                target: bubble
                                property: "opacity"
                                from: 1
                                to: 0
                                duration: bubble.modelData.rise * 0.52
                                easing.type: Easing.InQuad
                            }
                        }
                    }
                }
            }
        }
    }

    QtObject {
        id: handoff
        function startBubbles() {
            bubbleField.visible = true;
            bubbleField.startAll();
            blocksContainer.visible = false;
            root.peaked();
            finishTimer.interval = bubbleField.maxDuration + 180;
            finishTimer.restart();
            safetyTimer.interval = bubbleField.maxDuration + 800;
            safetyTimer.restart();
        }
    }
}
