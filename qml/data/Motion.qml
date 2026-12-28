pragma Singleton
import QtQuick

// Global tunable animation pacing singleton (Phase B Rev 3: punchy & smooth, 1.6x base, exits ~30% faster)
QtObject {
    id: motion

    property real speed: 1.6

    function ms(baseMs) {
        return Math.max(16, Math.round(baseMs * speed));
    }

    function exitMs(baseMs) {
        return Math.max(16, Math.round(baseMs * speed * 0.70));
    }
}
