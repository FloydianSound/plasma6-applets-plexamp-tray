import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: configPage

    property alias cfg_plexampUrl: urlField.text
    property alias cfg_idleUnloadSeconds: unloadSpin.value
    property alias cfg_popupWidth: widthSpin.value
    property alias cfg_popupHeight: heightSpin.value

    Kirigami.FormLayout {
        QQC2.TextField {
            id: urlField
            Kirigami.FormData.label: "Plexamp Headless URL:"
            placeholderText: "http://127.0.0.1:32500"
            Layout.fillWidth: true
        }

        QQC2.SpinBox {
            id: unloadSpin
            Kirigami.FormData.label: "Idle WebEngine unload (s):"
            from: 0
            to: 3600
            stepSize: 15
            editable: true
        }

        QQC2.Label {
            text: "Set to 0 to keep the web view warm in RAM while closed."
            font: Kirigami.Theme.smallFont
            opacity: 0.7
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        QQC2.SpinBox {
            id: widthSpin
            Kirigami.FormData.label: "Popup width (px):"
            from: 340
            to: 900
            stepSize: 10
            editable: true
        }

        QQC2.SpinBox {
            id: heightSpin
            Kirigami.FormData.label: "Popup height (px):"
            from: 480
            to: 1200
            stepSize: 10
            editable: true
        }
    }
}
