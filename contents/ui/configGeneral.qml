import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.kquickcontrols as KQC

KCM.SimpleKCM {
    property alias cfg_cornerRadius: corner.value
    property alias cfg_coverRadius: coverR.value
    property alias cfg_blurBackground: blur.checked
    property alias cfg_dimming: dim.value
    property alias cfg_showSourceIcon: srcIcon.checked
    property alias cfg_showAlbum: album.checked
    property alias cfg_waveAnimation: wave.checked
    property alias cfg_showShuffleRepeat: shufRep.checked
    property alias cfg_launchApp: launch.text
    property string cfg_accentColor

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: corner
            Kirigami.FormData.label: "Card corner radius:"
            from: 0; to: 30
        }
        QQC2.SpinBox {
            id: coverR
            Kirigami.FormData.label: "Cover corner radius:"
            from: 0; to: 30
        }
        KQC.ColorButton {
            id: accent
            Kirigami.FormData.label: "Accent colour:"
            Component.onCompleted: color = cfg_accentColor
            onColorChanged: cfg_accentColor = color.toString()
        }

        Item { Kirigami.FormData.isSection: true }

        QQC2.CheckBox {
            id: blur
            Kirigami.FormData.label: "Background:"
            text: "Blurred album art"
        }
        RowLayout {
            Kirigami.FormData.label: "Darkness:"
            QQC2.Slider { id: dim; from: 0; to: 90; stepSize: 5 }
            QQC2.Label { text: Math.round(dim.value) + "%" }
        }

        Item { Kirigami.FormData.isSection: true }

        QQC2.CheckBox {
            id: srcIcon
            Kirigami.FormData.label: "Show:"
            text: "Source app icon"
        }
        QQC2.CheckBox { id: album; text: "Album name" }
        QQC2.CheckBox { id: wave; text: "Animated wave" }
        QQC2.CheckBox { id: shufRep; text: "Repeat button" }

        Item { Kirigami.FormData.isSection: true }

        QQC2.TextField {
            id: launch
            Kirigami.FormData.label: "App to open when idle:"
            placeholderText: "auto (last player)"
            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        }
        QQC2.Label {
            text: "Desktop file name, e.g. spotify or chrome-xxxx-Default"
            opacity: 0.6
            font: Kirigami.Theme.smallFont
        }
    }
}
