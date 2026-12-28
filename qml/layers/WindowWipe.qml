import QtQuick
import "../data" as Dat

// Phase 5H (Tier 1 Hot): P5X Diagonal Window-Wipe Transition (GPU D3D11 Shader!)
// - Supports BOTH Left-to-Right (reverse=false) and Right-to-Left (reverse=true) sweeps
// - Supports 2-stage Un-Maximize chain: fullscreen Right-to-Left -> measures new window size -> Left-to-Right!
// - Stays hot & hidden (0.0% idle CPU/GPU) for instant <8ms response!
Window {
    id: win

    title: "P3R Kotone — Window Wipe"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    color: "transparent"
    visible: false

    property int targetHwnd: 0
    property int chainHwnd: 0
    property bool hasCap: false
    property bool isReverse: false
    property int captureSeq: 0
    property real sweepVal: -0.25

    signal finished()

    function startWipe(hwnd, gx, gy, gw, gh, hasCapture, seq, reverse, nextChainHwnd) {
        wipeSeq.stop();
        targetHwnd = hwnd;
        chainHwnd = nextChainHwnd || 0;
        hasCap = hasCapture;
        isReverse = Boolean(reverse);
        captureSeq = seq;
        win.x = gx;
        win.y = gy;
        win.width = Math.max(120, gw);
        win.height = Math.max(90, gh);
        sweepVal = -0.25;

        win.show();
        WindowHelper.showPassiveOsd(win);
        Sfx.play(isReverse ? "wipe_out" : "wipe_in");
        wipeSeq.restart();
    }

    SequentialAnimation {
        id: wipeSeq
        NumberAnimation {
            target: win
            property: "sweepVal"
            from: -0.25
            to: 1.48
            duration: win.chainHwnd > 0
                ? Math.max(110, Math.round(Shell.wipeDurationMs * 0.72))
                : Shell.wipeDurationMs
            easing.type: Easing.OutExpo
        }
        ScriptAction {
            script: {
                // Never steal focus back to the previous app if user already reopened Alt+Tab / Hub / Search!
                if (win.targetHwnd > 0 && !Shell.altTabOpen && !Shell.dialogueHubOpen && !Shell.searchAppOpen) {
                    ActiveWindows.activateWindow(win.targetHwnd);
                }
            }
        }
        PauseAnimation { duration: 18 }
        ScriptAction {
            script: {
                var nextHwnd = win.chainHwnd;
                win.chainHwnd = 0;
                win.targetHwnd = 0;
                win.hide();
                ActiveWindows.clearWipeCapture();
                if (nextHwnd > 0) {
                    // Stage 2 of Un-Maximize: now measure the restored window's exact new box & wipe L->R!
                    ActiveWindows.triggerWindowBoundsWipe(nextHwnd);
                } else {
                    win.finished();
                }
            }
        }
    }

    Image {
        id: capImg
        anchors.fill: parent
        visible: false
        cache: false
        asynchronous: false
        source: (win.hasCap && win.captureSeq > 0) ? ("image://wipecap/" + win.captureSeq) : ""
        layer.enabled: win.hasCap
        layer.smooth: true
    }

    ShaderEffect {
        anchors.fill: parent
        property variant winTex: capImg
        property real sweep: win.sweepVal
        property real darkHour: Dat.Colors.darkHour ? 1.0 : 0.0
        property real hasCapture: win.hasCap ? 1.0 : 0.0
        property real reverseDir: win.isReverse ? 1.0 : 0.0
        fragmentShader: "../shaders/window_wipe.frag.qsb"
    }
}
