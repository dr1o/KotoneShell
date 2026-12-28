import QtQuick
import QtQuick3D
import "../assets/pq2_kotone/qt3d"

// Standalone Live 3D Chibi PQ2 Kotone Demo (QtQuick3D on D3D11)
// - Drag horizontally to spin her 360 degrees
// - Click to make her bounce happily
// - Right-click or press Esc to close demo
Window {
    id: demoWin
    width: 340
    height: 400
    visible: true
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    title: "PQ2 Chibi Kotone — 3D Demo"

    property real yawAngle: 12
    property real bounceY: 0
    property real camDist: 330

    SequentialAnimation {
        id: happyJump
        NumberAnimation { target: demoWin; property: "bounceY"; to: 26; duration: 160; easing.type: Easing.OutQuad }
        NumberAnimation { target: demoWin; property: "bounceY"; to: 0; duration: 240; easing.type: Easing.OutBounce }
    }

    View3D {
        id: view3d
        anchors.fill: parent
        environment: SceneEnvironment {
            clearColor: "transparent"
            backgroundMode: SceneEnvironment.Transparent
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: SceneEnvironment.High
        }

        PerspectiveCamera {
            id: cam
            position: Qt.vector3d(0, 96, demoWin.camDist)
            eulerRotation.x: -4
            fieldOfView: 36
        }

        // Soft anime key light + Kotone pink rim light + cool fill
        DirectionalLight {
            eulerRotation.x: -25
            eulerRotation.y: -25
            brightness: 1.5
            ambientColor: Qt.rgba(0.65, 0.62, 0.66, 1.0)
        }
        DirectionalLight {
            eulerRotation.x: -10
            eulerRotation.y: 145
            color: "#FF85B3"
            brightness: 0.9
        }

        // 3D Chibi PQ2 Kotone Root Node (gentle idle float + breath + interactive spin!)
        Node {
            id: kotoneHolder
            position: Qt.vector3d(0, demoWin.bounceY + idleBob, 0)
            eulerRotation.y: demoWin.yawAngle + idleSway
            scale: Qt.vector3d(1, 1.0 + idleBreath, 1)

            property real idleBob: 0
            property real idleSway: 0
            property real idleBreath: 0

            SequentialAnimation on idleBob {
                running: true
                loops: Animation.Infinite
                NumberAnimation { from: 0; to: 4.5; duration: 950; easing.type: Easing.InOutSine }
                NumberAnimation { from: 4.5; to: 0; duration: 950; easing.type: Easing.InOutSine }
            }

            SequentialAnimation on idleSway {
                running: true
                loops: Animation.Infinite
                NumberAnimation { from: -5; to: 5; duration: 1900; easing.type: Easing.InOutSine }
                NumberAnimation { from: 5; to: -5; duration: 1900; easing.type: Easing.InOutSine }
            }

            SequentialAnimation on idleBreath {
                running: true
                loops: Animation.Infinite
                NumberAnimation { from: 0.0; to: 0.018; duration: 1100; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.018; to: 0.0; duration: 1100; easing.type: Easing.InOutSine }
            }

            Pc013_model {
                id: kotoneModel
            }
        }
    }

    // Minimal P3R Caption Pill at Bottom
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        width: 280
        height: 28

        Rectangle {
            anchors.fill: parent
            color: "#DD1A0511"
            border.color: "#FF4D88"
            border.width: 1.5
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }
        Text {
            anchors.centerIn: parent
            text: "DRAG: SPIN  ·  CLICK: HOP  ·  ESC: CLOSE"
            font.pixelSize: 10
            font.bold: true
            font.italic: true
            color: "#FFFFFF"
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property real lastX: 0
        property bool moved: false

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                Qt.quit();
                return;
            }
            lastX = mouse.x;
            moved = false;
        }
        onPositionChanged: mouse => {
            if (pressed && (mouse.buttons & Qt.LeftButton)) {
                var dx = mouse.x - lastX;
                if (Math.abs(dx) > 2) moved = true;
                demoWin.yawAngle += dx * 0.85;
                lastX = mouse.x;
            }
        }
        onReleased: mouse => {
            if (mouse.button === Qt.LeftButton && !moved) {
                happyJump.restart();
            }
        }
        onWheel: wheel => {
            demoWin.camDist = Math.max(180, Math.min(520, demoWin.camDist - wheel.angleDelta.y * 0.25));
        }
    }

    Item {
        focus: true
        Keys.onEscapePressed: Qt.quit()
    }
}
