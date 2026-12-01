import QtQuick
import QtQuick.Layouts
import QtWebEngine
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    readonly property url plexampUrl: Plasmoid.configuration.plexampUrl || "http://127.0.0.1:32500"
    readonly property int idleUnloadMs: Math.max(0, Plasmoid.configuration.idleUnloadSeconds) * 1000
    readonly property int cardWidth: Math.max(340, Plasmoid.configuration.popupWidth || 390)
    readonly property int cardHeight: Math.max(480, Plasmoid.configuration.popupHeight || 660)
    readonly property bool inPanel: [
        PlasmaCore.Types.TopEdge,
        PlasmaCore.Types.RightEdge,
        PlasmaCore.Types.BottomEdge,
        PlasmaCore.Types.LeftEdge,
    ].includes(Plasmoid.location)
    readonly property bool hostDrawsHeading: Boolean(
        Plasmoid.containmentDisplayHints & PlasmaCore.Types.ContainmentDrawsPlasmoidHeading
    )

    property bool pinned: false
    property bool webActive: false
    property bool loadFailed: false
    property string lastError: ""

    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 10
    hideOnWindowDeactivate: !root.pinned

    Plasmoid.backgroundHints: root.inPanel ? PlasmaCore.Types.NoBackground : PlasmaCore.Types.DefaultBackground

    toolTipMainText: "Plexamp Tray"
    toolTipSubText: "Click to open Plexamp"

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: "Reload Plexamp Card"
            icon.name: "view-refresh"
            onTriggered: root.reloadCard()
        },
        PlasmaCore.Action {
            text: "Restart Plexamp Audio Service"
            icon.name: "system-reboot"
            onTriggered: {
                serviceRunner.connectSource("systemctl --user restart plexamp-tray-daemon.service plexamp-tray-mpris.service");
                restartReloadTimer.restart();
            }
        }
    ]

    Plasma5Support.DataSource {
        id: serviceRunner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName);
        }
    }

    function reloadCard() {
        loadFailed = false;
        lastError = "";
        unloadTimer.stop();
        if (!webActive) {
            webActive = true;
            return;
        }
        if (fullRep.webView) {
            fullRep.webView.url = plexampUrl;
            fullRep.webView.reloadAndBypassCache();
        }
    }

    Component.onCompleted: {
        if (expanded) {
            webActive = true;
        }
    }

    onExpandedChanged: {
        if (expanded) {
            unloadTimer.stop();
            loadFailed = false;
            webActive = true;
            if (fullRep.webView) {
                fullRep.webView.forceActiveFocus();
            }
        } else if (idleUnloadMs > 0) {
            unloadTimer.restart();
        }
    }

    Timer {
        id: unloadTimer
        interval: Math.max(1000, root.idleUnloadMs)
        repeat: false
        onTriggered: {
            if (!root.expanded && root.idleUnloadMs > 0) {
                root.webActive = false;
            }
        }
    }

    Timer {
        id: restartReloadTimer
        interval: 2500
        repeat: false
        onTriggered: {
            if (root.expanded) {
                root.reloadCard();
            }
        }
    }

    compactRepresentation: Item {
        id: compactRep
        Layout.minimumWidth: Kirigami.Units.iconSizes.small
        Layout.minimumHeight: Kirigami.Units.iconSizes.small

        Kirigami.Icon {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            source: Qt.resolvedUrl("../icons/plexamp-tray.svg")
            active: compactMouse.containsMouse
        }

        MouseArea {
            id: compactMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.expanded = !root.expanded
        }
    }

    fullRepresentation: PlasmaExtras.Representation {
        id: fullRep
        readonly property var webView: webLoader.item

        implicitWidth: root.cardWidth
        implicitHeight: root.cardHeight
        Layout.minimumWidth: 340
        Layout.minimumHeight: 480
        Layout.preferredWidth: root.cardWidth
        Layout.preferredHeight: root.cardHeight
        collapseMarginsHint: true

        padding: 0
        topPadding: 0
        bottomPadding: 0
        leftPadding: 0
        rightPadding: 0
        background: null

        header: PlasmaExtras.PlasmoidHeading {
            visible: !root.hostDrawsHeading
            contentHeight: Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.smallSpacing * 2

            RowLayout {
                anchors.fill: parent
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Icon {
                    source: Qt.resolvedUrl("../icons/plexamp-tray.svg")
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }

                PlasmaComponents3.Label {
                    text: "Plexamp"
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }

                PlasmaComponents3.ToolButton {
                    icon.name: "window-pin"
                    checkable: true
                    checked: root.pinned
                    onToggled: root.pinned = checked
                    display: PlasmaComponents3.AbstractButton.IconOnly
                    PlasmaComponents3.ToolTip.text: root.pinned ? "Unpin popup" : "Keep open"
                    PlasmaComponents3.ToolTip.visible: hovered
                }
            }
        }

        contentItem: Item {
            Rectangle {
                anchors.fill: parent
                color: "#141414"
            }

            WebEngineProfile {
                id: plexampProfile
                storageName: "plexamp-tray"
                offTheRecord: false
            }

            Loader {
                id: webLoader
                anchors.fill: parent
                active: root.webActive
                sourceComponent: Component {
                    WebEngineView {
                        id: view
                        anchors.fill: parent
                        profile: plexampProfile
                        backgroundColor: "#141414"
                        url: root.plexampUrl

                        settings.javascriptEnabled: true
                        settings.localStorageEnabled: true
                        settings.playbackRequiresUserGesture: false

                        onLoadingChanged: function(loadRequest) {
                            if (loadRequest.status === WebEngineView.LoadFailedStatus) {
                                root.loadFailed = true;
                                root.lastError = loadRequest.errorString || ("Unable to reach Plexamp at " + root.plexampUrl);
                            } else if (loadRequest.status === WebEngineView.LoadSucceededStatus) {
                                root.loadFailed = false;
                                root.lastError = "";
                            }
                        }

                        Component.onCompleted: forceActiveFocus()
                    }
                }
            }

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 3
                spacing: Kirigami.Units.largeSpacing
                visible: root.loadFailed || !root.webActive

                Kirigami.Icon {
                    source: Qt.resolvedUrl("../icons/plexamp-tray.svg")
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56
                }

                PlasmaComponents3.Label {
                    text: root.loadFailed ? "Plexamp Headless isn't responding" : "Waking Plexamp..."
                    horizontalAlignment: Text.AlignHCenter
                    font.weight: Font.DemiBold
                    color: "#f2f2f2"
                    Layout.fillWidth: true
                }

                PlasmaComponents3.Label {
                    text: root.loadFailed
                        ? (root.lastError + "\nCheck that plexamp-headless is running or adjust the URL in widget settings.")
                        : ("Connecting to " + root.plexampUrl)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    opacity: 0.75
                    color: "#d0d0d0"
                    Layout.fillWidth: true
                }

                PlasmaComponents3.Button {
                    text: "Retry"
                    icon.name: "view-refresh"
                    visible: root.loadFailed
                    Layout.alignment: Qt.AlignHCenter
                    onClicked: root.reloadCard()
                }
            }
        }
    }
}
