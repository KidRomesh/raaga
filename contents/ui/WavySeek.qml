import QtQuick
import org.kde.kirigami as Kirigami

// Squiggly seek bar: animated sine wave for the played part, flat line for the rest.
Item {
    id: seek

    property real position: 0      // microseconds
    property real length: 0        // microseconds
    property bool playing: false
    property bool canSeek: true
    property color accent: "#7b83ff"
    signal seekRequested(real pos)

    implicitHeight: Kirigami.Units.gridUnit * 1.2

    property real dragFrac: -1
    readonly property real frac: dragFrac >= 0 ? dragFrac
        : (length > 0 ? Math.max(0, Math.min(1, position / length)) : 0)

    // wave amplitude eases in/out on play/pause
    property real amp: playing ? 1 : 0
    Behavior on amp { NumberAnimation { duration: 300; easing.type: Easing.InOutQuad } }

    property real phase: 0
    NumberAnimation on phase {
        from: 0; to: Math.PI * 2
        duration: 1400
        loops: Animation.Infinite
        running: seek.amp > 0 && seek.visible
    }

    onPhaseChanged: canvas.requestPaint()
    onFracChanged: canvas.requestPaint()
    onAmpChanged: canvas.requestPaint()

    readonly property int pad: 7

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const w = width, h = height, mid = h / 2
            const x0 = seek.pad, x1 = w - seek.pad
            const xp = x0 + (x1 - x0) * seek.frac
            const a = h * 0.18 * seek.amp
            const wl = 16   // wavelength in px

            ctx.lineWidth = 3
            ctx.lineCap = "round"

            // played: wave
            ctx.strokeStyle = seek.accent
            ctx.beginPath()
            let first = true
            for (let x = x0; x <= xp; x += 1) {
                const y = mid + a * Math.sin((x - x0) / wl * 2 * Math.PI - seek.phase)
                if (first) { ctx.moveTo(x, y); first = false } else ctx.lineTo(x, y)
            }
            ctx.stroke()

            // remaining: flat, faded
            const t = Kirigami.Theme.textColor
            ctx.strokeStyle = "rgba(" + Math.round(t.r * 255) + "," + Math.round(t.g * 255)
                + "," + Math.round(t.b * 255) + ",0.25)"
            ctx.beginPath()
            ctx.moveTo(Math.min(xp + 5, x1), mid)
            ctx.lineTo(x1, mid)
            ctx.stroke()

            // thumb: vertical pill
            ctx.strokeStyle = seek.accent
            ctx.lineWidth = 4
            ctx.beginPath()
            ctx.moveTo(xp, mid - h * 0.32)
            ctx.lineTo(xp, mid + h * 0.32)
            ctx.stroke()
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: seek.canSeek && seek.length > 0
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        function f(mx) { return Math.max(0, Math.min(1, (mx - seek.pad) / (width - 2 * seek.pad))) }
        onPressed: (m) => seek.dragFrac = f(m.x)
        onPositionChanged: (m) => { if (pressed) seek.dragFrac = f(m.x) }
        onReleased: {
            seek.seekRequested(seek.dragFrac * seek.length)
            seek.dragFrac = -1
        }
    }
}
