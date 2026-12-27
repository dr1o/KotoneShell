pragma Singleton
import QtQuick

QtObject {
    id: root

    property var now: new Date()

    property Timer _clock: Timer {
        interval: 15000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    readonly property real synodicMonth: 29.53058867

    function synodicAge(dateObj) {
        const refNewMoon = new Date(Date.UTC(2000, 0, 6, 18, 14));
        const diffDays = (dateObj - refNewMoon) / 86400000;
        return ((diffDays % synodicMonth) + synodicMonth) % synodicMonth;
    }

    function moonDegreeFor(dateObj) {
        const age = synodicAge(dateObj);
        var deg = 360 - Math.floor((age / synodicMonth) * 360);
        if (deg >= 355 || deg <= 5) return 0;
        if (deg >= 175 && deg <= 185) return 180;
        return deg;
    }

    function moonPhaseNameFor(dateObj) {
        const age = synodicAge(dateObj);
        const names = [
            "NEW MOON",
            "WAXING CRESCENT",
            "FIRST QUARTER",
            "WAXING GIBBOUS",
            "FULL MOON",
            "WANING GIBBOUS",
            "LAST QUARTER",
            "WANING CRESCENT"
        ];
        const idx = Math.floor((age / synodicMonth) * 8 + 0.5) % 8;
        return names[idx];
    }

    function daysUntilFullMoon(dateObj) {
        const age = synodicAge(dateObj);
        const fullAge = synodicMonth * 0.5;
        var delta = fullAge - age;
        if (delta < -0.5) delta += synodicMonth;
        return Math.max(0, Math.round(delta));
    }

    readonly property string time: {
        const h = now.getHours().toString().padStart(2, "0");
        const m = now.getMinutes().toString().padStart(2, "0");
        return h + ":" + m;
    }

    readonly property string date: {
        const months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
        return months[now.getMonth()] + "·" + now.getDate().toString().padStart(2, "0");
    }

    readonly property string weekday: {
        const days = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
        return days[now.getDay()];
    }

    readonly property string phaseName: {
        const h = now.getHours();
        if (h < 5) return "DARK HOUR";
        if (h < 12) return "MORNING";
        if (h < 17) return "AFTERNOON";
        return "EVENING";
    }

    readonly property real moonPhaseDegree: moonDegreeFor(now)
    readonly property string moonPhaseName: moonPhaseNameFor(now)
    readonly property int daysToFullMoon: daysUntilFullMoon(now)
}
