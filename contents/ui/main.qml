import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    readonly property var cfg: Plasmoid.configuration
    readonly property color fg: "white"
    readonly property color accent: cfg.accentColor || "white"
    readonly property real gu: Kirigami.Units.gridUnit

    // =====================================================================
    // Data layer: poll playerctl once a second (reads MPRIS straight from D-Bus)
    // =====================================================================
    readonly property string sep: "|~|"
    readonly property string pollCmd: "playerctl -a metadata --format '"
        + ["{{playerInstance}}", "{{status}}", "{{position}}", "{{mpris:length}}",
           "{{title}}", "{{artist}}", "{{album}}", "{{mpris:artUrl}}", "{{loop}}", "{{volume}}", "{{kde:pid}}", "{{xesam:url}}"]
          .join(sep) + "' 2>/dev/null"

    property string curName: ""
    property string chromeName: ""
    property string status: ""
    property real rawPos: 0
    property real length: 0
    property string liveTitle: ""
    property string liveArtist: ""
    property string liveAlbum: ""
    property string liveArt: ""
    property string loopStatus: "None"
    property real volume: 0
    property bool live: false

    readonly property bool playing: live && status === "Playing"
    property bool isRadio: false
    property string liveUrl: ""
    property string stationUrl: ""
    property var station: null

    // RadioGlobe keeps its stations (name, logo, codec…) in the Plasma config — look the stream up there
    function lookupStation() {
        run("grep -h -E '^(lastStation|history|favorites)=' ~/.config/plasma-org.kde.plasma.desktop-appletsrc"
            + " | sed 's/^/RAAGA_ST /'")
    }
    function parseStations(out) {
        let all = []
        for (const line of out.split("\n")) {
            const m = line.match(/^RAAGA_ST [a-zA-Z]+=(.*)$/)
            if (!m) continue
            try {
                const v = JSON.parse(m[1])
                all = all.concat(Array.isArray(v) ? v : [v])
            } catch (e) {}
        }
        const hit = all.find(x => x && x.url === stationUrl)
        if (hit) station = hit
    }
    readonly property bool isBrowser: /plasma-browser-integration|chrom|firefox|brave|vivaldi|edge|opera/i.test(curName)
    readonly property real position: live ? Math.min(rawPos, length > 0 ? length : rawPos) : 0

    // run a shell command (unique source name so the engine re-runs it)
    property int runId: 0
    function run(cmd) { runId++; exec.connectSource(cmd + " #" + runId) }
    function ctl(args) { if (curName !== "") run("playerctl -p '" + curName + "' " + args) }
    function nav(args) {
        const target = (isBrowser && chromeName !== "") ? chromeName : curName
        if (target !== "") run("playerctl -p '" + target + "' " + args)
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            const out = data["stdout"] || ""
            if (source.startsWith(root.pollCmd)) root.parse(out)
            else {
                if (out.indexOf("RAAGA_ST ") >= 0) { root.parseStations(out); return }
                const m = out.match(/RAAGA_ART (\S+)/)
                if (m) { root.artSrc = "file://" + m[1]; root.cfg.lastArtSrc = root.artSrc }
            }
            disconnectSource(source)
        }
    }
    Timer {
        interval: 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.run(root.pollCmd)
    }

    function parse(out) {
        const ps = out.split("\n").filter(l => l.indexOf(sep) >= 0).map(l => {
            const f = l.split(sep)
            return { name: f[0], status: f[1], pos: Number(f[2]) || 0, len: Number(f[3]) || 0,
                     title: f[4] || "", artist: f[5] || "", album: f[6] || "", art: f[7] || "",
                     loop: f[8] || "None", vol: parseFloat(f[9]) || 0, pid: f[10] || "", url: f[11] || "" }
        })
        // Browsers' own players (chromium.*, brave.*): thin metadata, accurate timing
        const isRaw = x => /^(chromium|chrome|brave)/i.test(x.name)
        const raws = ps.filter(isRaw)
        // Prefer the KDE extension; fall back to a raw browser player if that's all there is
        let cands = ps.filter(x => !isRaw(x) && x.title !== "")
        if (cands.length === 0) cands = raws.filter(x => x.title !== "")

        const p = cands.find(x => x.status === "Playing") || cands.find(x => x.name === curName) || cands[0]
        if (!p) { live = false; isRadio = false; return }

        // raw browser player: its "art" is just the browser icon — drop it
        if (isRaw(p)) p.art = ""

        // the raw player belonging to the same browser process (kde:pid), else any with timing
        const chrome = (p.pid !== "" && raws.find(x => x.name.endsWith("instance" + p.pid)))
                       || raws.find(x => x.len > 0) || null

        // extension song: take position/length from the browser's own player
        if (/plasma-browser-integration/.test(p.name) && chrome && chrome.len > 0) {
            p.pos = chrome.pos
            p.len = chrome.len
        }
        chromeName = chrome ? chrome.name : ""

        // ---- radio: live streams (RadioGlobe/mpv, or anything with no real length) ----
        const radio = p.len <= 0 || /radio/i.test(p.name)
            || (!/plasma-browser|chrom|brave|firefox/i.test(p.name)
                && p.artist === "" && p.art === "" && /^https?:/.test(p.url))
        isRadio = radio
        if (radio) {
            if (p.url !== stationUrl) { stationUrl = p.url; station = null; lookupStation() }
            const st = station
            const app = /^mpv\./.test(p.name) ? p.name.split(".")[1] : p.name.split(".")[0]
            const junk = /^\s*\d*\s*$/.test(p.title) || p.title.trim().length <= 2
            p.title = st ? st.name : (junk ? "Live radio" : p.title)
            p.artist = st ? [st.state || st.country,
                             ((st.codec && st.codec !== "UNKNOWN") ? st.codec : "") + (st.bitrate ? " " + st.bitrate + " kbps" : "")]
                            .map(x => (x || "").trim()).filter(x => x !== "").join("  ·  ")
                          : app
            p.album = ""
            p.art = (st && st.favicon && !/sedoparking/i.test(st.favicon)) ? st.favicon : ""
            p.len = 0          // no seek bar: LIVE pill instead
        }
        liveUrl = p.url


        curName = p.name
        status = p.status
        rawPos = p.pos
        length = p.len
        liveArtist = p.artist
        liveAlbum = p.album
        loopStatus = p.loop
        volume = p.vol
        liveArt = p.art
        liveTitle = p.title.replace(/\s*\|\s*YouTube Music$/, "")
        live = true
        remember()

        // our own repeat-one for browsers
        if (isBrowser && localRepeatOne && status === "Playing" && length > 0
                && rawPos >= length - 1300000) {
            rawPos = 0
            ctl("position 0")
        }
        if (pendingPlay && status === "Paused") { pendingPlay = false; ctl("play") }
        else if (pendingPlay && status === "Playing") pendingPlay = false
    }

    // ---------- Album art ----------
    // The browser rewrites one /tmp file for every song (and sometimes swaps in the
    // app icon, e.g. after a repeat seek). So: show it once per song, then take our
    // own copy at 1.5 s and 4 s and stick with that copy for the rest of the song.
    property string artTitle: ""
    property int artBump: 0
    property int snapCount: 0
    onLiveTitleChanged: { artBump++; snapCount = 0; artSnap.interval = 1500; artSnap.restart() }
    Timer {
        id: artSnap
        onTriggered: {
            root.snapshot()
            root.snapCount++
            if (root.snapCount < 2) { interval = 2500; restart() }
        }
    }
    function snapshot() {
        if (!live || liveArt === "") return
        if (liveArt.startsWith("file://")) {
            const src = decodeURIComponent(liveArt.substring(7).split("?")[0])
            const name = "art-" + Date.now() + ".jpg"
            run("d=$HOME/.cache/raaga; mkdir -p $d && cp '" + src + "' $d/" + name
                + " && find $d -name 'art-*.jpg' ! -name " + name + " -delete; echo RAAGA_ART $d/" + name)
        } else {
            artSrc = liveArt
            cfg.lastArtSrc = liveArt
        }
    }

    // ---------- Last-known song (kept when the app closes) ----------
    property string title: ""
    property string artist: ""
    property string album: ""
    property string artSrc: ""
    property string lastName: ""
    property string lastUrl: ""
    readonly property bool lastWasRadio: /radio|^mpv/i.test(lastName)

    function remember() {
        if (!live) return
        // same song + empty field = the browser dropped it mid-song; keep what we had
        const sameSong = (title === liveTitle)
        if (!sameSong || liveArtist !== "") artist = liveArtist
        if (!sameSong || liveAlbum !== "") album = liveAlbum
        title = liveTitle
        if (artTitle !== liveTitle) {
            artTitle = liveTitle
            artSrc = liveArt !== "" ? liveArt + (liveArt.indexOf("?") >= 0 ? "&" : "?") + "r=" + artBump : ""
            cfg.lastArtSrc = artSrc
        }
        lastName = curName
        if (cfg.lastTitle !== title) cfg.lastTitle = title
        if (cfg.lastArtist !== artist) cfg.lastArtist = artist
        if (cfg.lastAlbum !== album) cfg.lastAlbum = album
        if (cfg.lastName !== lastName) cfg.lastName = lastName
        lastUrl = liveUrl
        if (cfg.lastUrl !== lastUrl) cfg.lastUrl = lastUrl
    }

    // restore the last song after a reboot / plasmashell restart
    Component.onCompleted: {
        title = cfg.lastTitle || ""
        artist = cfg.lastArtist || ""
        album = cfg.lastAlbum || ""
        artSrc = cfg.lastArtSrc || ""
        lastName = cfg.lastName || ""
        lastUrl = cfg.lastUrl || ""
        artTitle = title
    }

    readonly property string ytmIcon: (cfg.launchApp || "").replace(/\.desktop$/, "")
    readonly property string sourceIcon:
          lastName === "" ? ""
        : lastWasRadio ? Qt.resolvedUrl("../images/radio.svg")
        : (/spotify/i.test(lastName) || /open\.spotify\.com/.test(lastUrl)) ? "spotify"
        : /music\.youtube\.com/.test(lastUrl) ? (ytmIcon || "audio-x-generic")
        : /brave/i.test(lastName) ? "brave-browser"
        : /plasma-browser-integration|chrom/i.test(lastName) ? (lastUrl === "" ? (ytmIcon || "google-chrome") : "google-chrome")
        : "audio-x-generic"

    // ---------- Repeat ----------
    property bool localRepeatOne: false
    function cycleRepeat() {
        if (isBrowser) { localRepeatOne = !localRepeatOne; return }
        const next = loopStatus === "None" ? "Playlist" : loopStatus === "Playlist" ? "Track" : "None"
        loopStatus = next
        ctl("loop " + next)
    }
    readonly property string repeatMode: isBrowser ? (localRepeatOne ? "Track" : "None") : loopStatus

    // ---------- Launch app when idle ----------
    property bool pendingPlay: false
    Timer { id: giveUp; interval: 30000; onTriggered: root.pendingPlay = false }

    function launchApp() {
        if (pendingPlay) return          // already launching — ignore extra clicks
        if (lastWasRadio) return         // RadioGlobe lives in the tray; nothing to open
        pendingPlay = true
        giveUp.restart()
        if (/spotify/i.test(lastName) || /open\.spotify\.com/.test(lastUrl)) {
            // Spotify's desktop file name depends on how it was installed
            run("gtk-launch spotify-launcher || gtk-launch spotify || gtk-launch com.spotify.Client"
                + " || spotify-launcher || spotify || flatpak run com.spotify.Client")
            return
        }
        let entry = (cfg.launchApp || "").trim().replace(/\.desktop$/, "")
        if (entry === "") return
        run("gtk-launch '" + entry + "' || kstart --application '" + entry + "'")
    }

    function mainAction() {
        if (live) { status = playing ? "Paused" : "Playing"; ctl("play-pause") }
        else launchApp()
    }
    // Browser apps: KWin blocks MPRIS Raise (focus-stealing prevention), so ask KWin
    // itself via a tiny generated script. Others: plain MPRIS Raise.
    readonly property string raiseJs: decodeURIComponent(Qt.resolvedUrl("../code/raise.js").toString().replace("file://", ""))
    function raiseApp() {
        if (!live) { launchApp(); return }
        if (isBrowser) {
            const key = (cfg.launchApp || "").trim().replace(/\.desktop$/, "")
                        .replace(/^chrome-/, "").replace(/-Default$/, "")
            const k = "busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting "
            run("sed 's/__KEY__/" + key + "/' '" + raiseJs + "' > /tmp/raaga-raise.js"
                + " && " + k + "unloadScript s raaga-raise >/dev/null 2>&1;"
                + " id=$(" + k + "loadScript ss /tmp/raaga-raise.js raaga-raise | awk '{print $2}')"
                + " && busctl --user call org.kde.KWin /Scripting/Script$id org.kde.kwin.Script run")
        } else {
            run("busctl --user call org.mpris.MediaPlayer2." + curName
                + " /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2 Raise")
        }
    }
    function seekTo(us) {
        rawPos = us
        ctl("position " + (us / 1000000).toFixed(2))
    }

    // ---------- Volume ----------
    function changeVol(d) {
        if (!live) return
        volume = Math.max(0, Math.min(1, volume + d))
        ctl("volume " + volume.toFixed(2))
        volOsd.restart()
    }
    Timer { id: volOsd; interval: 1000 }

    function fmt(us) {
        const s = Math.max(0, Math.floor(us / 1000000))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    switchWidth: gu * 14
    switchHeight: gu * 6
    toolTipMainText: title || "Nothing playing"
    toolTipSubText: artist

    // Small icon button; `active` shows an accent dot underneath
    component IconBtn: Item {
        id: b
        property string icon
        property real size: 18
        property bool active: false
        property bool toggle: false
        property string badge: ""
        signal clicked
        implicitWidth: 30
        implicitHeight: 32
        opacity: !enabled ? 0.3 : (ma.containsMouse || b.active ? 1 : (b.toggle ? 0.5 : 0.75))
        scale: ma.pressed ? 0.85 : 1
        Behavior on scale { NumberAnimation { duration: 100 } }
        Behavior on opacity { NumberAnimation { duration: 120 } }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: b.size; height: b.size
            source: b.icon
            isMask: true
            color: b.active ? root.accent : root.fg
        }
        Rectangle {
            visible: b.active && b.badge === ""
            width: 4; height: 4; radius: 2
            color: root.accent
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
        }
        Rectangle {
            visible: b.active && b.badge !== ""
            width: 12; height: 12; radius: 6
            color: root.accent
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 2
            PC3.Label {
                anchors.centerIn: parent
                text: b.badge
                font.pixelSize: 9
                font.weight: Font.Bold
                color: Kirigami.ColorUtils.brightnessForColor(root.accent) === Kirigami.ColorUtils.Light ? "#111" : "white"
            }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: b.clicked()
        }
    }

    fullRepresentation: Item {
        id: card

        readonly property real pad: root.gu * 0.75
        // cover never eats more than ~38% of the width
        readonly property real coverSize: Math.min(height - 2 * pad, width * 0.38)
        // narrow: drop shuffle/repeat to keep controls inside the card
        readonly property bool narrow: (width - coverSize - 3 * pad) < root.gu * 10

        Layout.preferredWidth: root.gu * 22
        Layout.preferredHeight: root.gu * 8
        Layout.minimumWidth: root.gu * 18
        Layout.minimumHeight: root.gu * 7
        clip: true

        // Scroll anywhere on the card = volume
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: (w) => {
                const steps = w.angleDelta.y / 120
                if (steps !== 0) root.changeVol(0.05 * steps)
            }
        }

        // ---------- Background ----------
        Item {
            id: bg
            anchors.fill: parent
            visible: false
            layer.enabled: true

            Rectangle { anchors.fill: parent; color: "#16161c" }

            Image {
                id: bgImg
                anchors.fill: parent
                anchors.margins: -40
                source: root.cfg.blurBackground ? root.artSrc : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(256, 256)
                cache: false
                asynchronous: true
                visible: false
            }
            MultiEffect {
                anchors.fill: bgImg
                source: bgImg
                visible: root.cfg.blurBackground
                blurEnabled: true
                blur: 1.0
                blurMax: 64
                saturation: 0.3
                opacity: bgImg.status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 400 } }
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, root.cfg.dimming / 100 * 0.65) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, root.cfg.dimming / 100) }
                }
            }
        }

        Rectangle {
            id: cardMask
            anchors.fill: parent
            radius: root.cfg.cornerRadius
            antialiasing: true
            visible: false
            layer.enabled: true
            layer.smooth: true
            layer.textureSize: Qt.size(width * 2, height * 2)
        }
        MultiEffect {
            anchors.fill: parent
            source: bg
            maskEnabled: true
            maskSource: cardMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            radius: root.cfg.cornerRadius
            antialiasing: true
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
        }

        // Source badge pinned to the corner
        Kirigami.Icon {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: card.pad
            width: 14; height: 14
            source: root.sourceIcon
            fallback: "audio-x-generic"
            visible: root.cfg.showSourceIcon && root.sourceIcon !== ""
            opacity: 0.6
        }

        // ---------- Foreground ----------
        RowLayout {
            anchors.fill: parent
            anchors.margins: card.pad
            spacing: card.pad

            // Cover — click: bring app forward, or launch + play when idle
            Item {
                id: cover
                Layout.preferredWidth: card.coverSize
                Layout.preferredHeight: card.coverSize
                Layout.alignment: Qt.AlignVCenter
                scale: coverMa.pressed ? 0.96 : 1
                Behavior on scale { NumberAnimation { duration: 100 } }

                Kirigami.ShadowedRectangle {
                    anchors.fill: parent
                    radius: root.cfg.coverRadius
                    color: "black"
                    shadow.size: 12
                    shadow.yOffset: 3
                    shadow.color: Qt.rgba(0, 0, 0, 0.5)
                }
                Rectangle {
                    id: coverMask
                    anchors.fill: parent
                    radius: root.cfg.coverRadius
                    antialiasing: true
                    visible: false
                    layer.enabled: true
                    layer.smooth: true
                    layer.textureSize: Qt.size(width * 2, height * 2)
                }
                Image {
                    id: coverImg
                    anchors.fill: parent
                    source: root.artSrc
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(width * 2, height * 2)
                    smooth: true
                    mipmap: true
                    cache: false
                    asynchronous: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: coverImg
                    maskEnabled: true
                    maskSource: coverMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                    opacity: coverImg.status === Image.Ready ? (root.live ? 1 : 0.55) : 0
                    Behavior on opacity { NumberAnimation { duration: 300 } }
                }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: parent.width * 0.4; height: width
                    visible: coverImg.status !== Image.Ready && !(root.isRadio || (!root.live && root.lastWasRadio))
                    source: "media-album-cover"
                    isMask: true
                    color: Qt.rgba(1, 1, 1, 0.4)
                }
                Image {
                    anchors.centerIn: parent
                    width: parent.width * 0.62; height: width
                    visible: coverImg.status !== Image.Ready && (root.isRadio || (!root.live && root.lastWasRadio))
                    source: Qt.resolvedUrl("../images/radio.svg")
                    sourceSize: Qt.size(width * 2, height * 2)
                    opacity: 0.85
                }

                // Idle: big play glyph over the faded cover
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: parent.width * 0.35; height: width
                    visible: !root.live && root.title !== ""
                    source: "media-playback-start"
                    isMask: true
                    color: "white"
                    opacity: coverMa.containsMouse ? 1 : 0.8
                }

                // Volume OSD
                Rectangle {
                    anchors.centerIn: parent
                    width: volLabel.implicitWidth + 16
                    height: volLabel.implicitHeight + 8
                    radius: height / 2
                    color: Qt.rgba(0, 0, 0, 0.65)
                    opacity: volOsd.running ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    PC3.Label {
                        id: volLabel
                        anchors.centerIn: parent
                        color: "white"
                        font: Kirigami.Theme.smallFont
                        text: "Vol " + Math.round(root.volume * 100) + "%"
                    }
                }

                MouseArea {
                    id: coverMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.raiseApp()
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                PC3.Label {
                    Layout.fillWidth: true
                    Layout.rightMargin: 18
                    text: root.title || "Nothing playing"
                    color: root.fg
                    font.weight: Font.Bold
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                    elide: Text.ElideRight
                }
                PC3.Label {
                    Layout.fillWidth: true
                    text: (root.cfg.showAlbum && root.album !== "" && root.album !== root.artist)
                          ? root.artist + "  ·  " + root.album : root.artist
                    color: root.fg
                    opacity: 0.7
                    elide: Text.ElideRight
                    visible: root.artist !== ""
                }

                Item { Layout.fillHeight: true }

                Item {
                    Layout.fillWidth: true
                    implicitHeight: root.gu * 1.2
                    visible: root.isRadio && root.live
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: liveRow.implicitWidth + 14
                        height: liveRow.implicitHeight + 6
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.12)
                        Row {
                            id: liveRow
                            anchors.centerIn: parent
                            spacing: 6
                            Rectangle {
                                width: 7; height: 7; radius: 3.5
                                anchors.verticalCenter: parent.verticalCenter
                                color: "#ff4d4d"
                                SequentialAnimation on opacity {
                                    running: root.playing
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.25; duration: 700 }
                                    NumberAnimation { to: 1; duration: 700 }
                                }
                            }
                            PC3.Label {
                                text: "LIVE"
                                color: root.fg
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 1
                            }
                        }
                    }
                }
                WavySeek {
                    Layout.fillWidth: true
                    visible: root.length > 0
                    position: root.position
                    length: root.length
                    playing: root.playing && root.cfg.waveAnimation
                    canSeek: root.live
                    accent: root.accent
                    onSeekRequested: (pos) => root.seekTo(pos)
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    PC3.Label {
                        text: root.length > 0 ? root.fmt(root.position) : ""
                        color: root.fg
                        opacity: 0.6
                        font: Kirigami.Theme.smallFont
                    }

                    Item { Layout.fillWidth: true }

                    IconBtn {
                        icon: "media-skip-backward"
                        enabled: root.live
                        onClicked: root.nav("previous")
                    }

                    Rectangle {
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        Layout.rightMargin: Kirigami.Units.smallSpacing
                        implicitWidth: 38
                        implicitHeight: 38
                        radius: 19
                        color: root.accent
                        opacity: root.title !== "" ? 1 : 0.4
                        scale: playMa.pressed ? 0.9 : (playMa.containsMouse ? 1.07 : 1)
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 18; height: 18
                            source: root.playing ? "media-playback-pause" : "media-playback-start"
                            isMask: true
                            color: Kirigami.ColorUtils.brightnessForColor(root.accent) === Kirigami.ColorUtils.Light ? "#111" : "white"
                        }
                        MouseArea {
                            id: playMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.mainAction()
                        }
                    }

                    IconBtn {
                        icon: "media-skip-forward"
                        enabled: root.live
                        onClicked: root.nav("next")
                    }
                    IconBtn {
                        visible: root.cfg.showShuffleRepeat && !card.narrow && !root.isRadio
                        toggle: true
                        size: 15
                        enabled: root.live
                        icon: "media-playlist-repeat"
                        active: root.repeatMode !== "None"
                        badge: root.repeatMode === "Track" ? "1" : ""
                        onClicked: root.cycleRepeat()
                    }

                    Item { Layout.fillWidth: true }

                    PC3.Label {
                        horizontalAlignment: Text.AlignRight
                        text: root.length > 0 ? root.fmt(root.length) : ""
                        color: root.fg
                        opacity: 0.6
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
        }
    }
}
