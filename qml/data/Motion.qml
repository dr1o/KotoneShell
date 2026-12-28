pragma Singleton
import QtQuick

// Global tunable animation pacing singleton (Phase B Rev 3: punchy & smooth, 1.6x base, exits ~30% faster)
// Also carries lightweight S.E.E.S. circle handoff coordinates for seamless Alt+Q <-> Alt+Tab position swaps!
QtObject {
    id: motion

    property real speed: 1.6

    // Cross-window S.E.E.S. circle handoff state (Alt+Q <-> Alt+Tab)
    property string circleHandoffFrom: ""   // "hub" | "alttab" | ""
    property real circleHandoffX: 0
    property real circleHandoffY: 0
    property real circleHandoffR: 162
    property real circleHandoffInnerAngle: 10.0
    property real circleHandoffRingAngle: 0.0
    property double circleHandoffTime: 0

    function ms(baseMs) {
        return Math.max(16, Math.round(baseMs * speed));
    }

    function exitMs(baseMs) {
        return Math.max(16, Math.round(baseMs * speed * 0.70));
    }

    function stashCircle(from, cx, cy, r, innerAng, ringAng) {
        circleHandoffFrom = from;
        circleHandoffX = cx;
        circleHandoffY = cy;
        circleHandoffR = r;
        circleHandoffInnerAngle = innerAng;
        circleHandoffRingAngle = ringAng;
        circleHandoffTime = Date.now();
    }

    function canConsumeCircle(expectedFrom) {
        return circleHandoffFrom === expectedFrom && (Date.now() - circleHandoffTime) < 600;
    }

    function clearCircleHandoff() {
        circleHandoffFrom = "";
    }
}
