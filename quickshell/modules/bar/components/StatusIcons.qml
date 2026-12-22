//
// The status pill: memory, disk, volume, network, bluetooth, battery.
//
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services
import qs.utils

StyledRect {
    id: root

    readonly property color colour: Colours.glass ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3secondary

    implicitWidth: Appearance.sizes.bar.innerWidth
    implicitHeight: column.implicitHeight + Appearance.padding.medium * 2

    color: Colours.tPalette.m3surfaceContainer
    radius: Appearance.rounding.full

    ColumnLayout {
        id: column

        anchors.centerIn: parent
        spacing: Appearance.spacing.small

        Repeater {
            model: Config.bar.statusIcons.entries

            Loader {
                required property string modelData

                Layout.alignment: Qt.AlignHCenter

                sourceComponent: {
                    switch (modelData) {
                    case "memory":
                        return memoryComp;
                    case "disk":
                        return diskComp;
                    case "audio":
                        return audioComp;
                    case "microphone":
                        return micComp;
                    case "network":
                        return networkComp;
                    case "bluetooth":
                        return bluetoothComp;
                    case "battery":
                        return batteryComp;
                    case "notifications":
                        return notifsComp;
                    }
                    return null;
                }
            }
        }
    }

    Component {
        id: memoryComp

        HoverIcon {
            icon: "memory"
            tooltip: Cpu.temperature >= 0 ? `${Mem.summary}\nCPU · ${Math.round(Cpu.temperature * 9 / 5 + 32)} °F` : Mem.summary

            // Only poll every second while the tooltip is actually up
            onHoveredChanged: {
                if (hovered) {
                    Mem.watch();
                    Cpu.watch();
                } else {
                    Mem.unwatch();
                    Cpu.unwatch();
                }
            }
        }
    }

    // Hovering reports free space, clicking opens the storage breakdown
    Component {
        id: diskComp

        Item {
            id: disk

            readonly property string tooltip: Disk.summary

            implicitWidth: diskIcon.implicitWidth
            implicitHeight: diskIcon.implicitHeight

            onTooltipChanged: ShellState.updateTooltip(disk, tooltip)

            StateLayer {
                // Square the hit area up without stretching the row
                anchors.fill: undefined
                anchors.centerIn: parent
                implicitWidth: implicitHeight
                implicitHeight: diskIcon.implicitHeight + Appearance.padding.small
                radius: Appearance.rounding.full
                color: root.colour

                onClicked: {
                    ShellState.diskY = disk.mapToItem(null, 0, disk.height / 2).y;
                    ShellState.disk = !ShellState.disk;
                }
                // Only poll at the faster rate while the tooltip is actually up
                onEntered: {
                    Disk.watch();
                    ShellState.showTooltip(disk, disk.tooltip, disk.mapToItem(null, 0, disk.height / 2).y);
                }
                onExited: {
                    Disk.unwatch();
                    ShellState.hideTooltip(disk);
                }
            }

            MaterialIcon {
                id: diskIcon

                anchors.centerIn: parent

                animate: true
                text: "hard_drive"
                color: root.colour
                fill: ShellState.disk ? 1 : 0
            }
        }
    }

    // Hovering reports the level, clicking opens the volume popout
    Component {
        id: audioComp

        Item {
            id: audio

            readonly property string tooltip: Audio.muted ? "Muted" : `Volume \u00b7 ${Math.round(Audio.volume * 100)}%`

            implicitWidth: audioIcon.implicitWidth
            implicitHeight: audioIcon.implicitHeight

            onTooltipChanged: ShellState.updateTooltip(audio, tooltip)

            StateLayer {
                // Square the hit area up without stretching the row
                anchors.fill: undefined
                anchors.centerIn: parent
                implicitWidth: implicitHeight
                implicitHeight: audioIcon.implicitHeight + Appearance.padding.small
                radius: Appearance.rounding.full
                color: root.colour

                onClicked: {
                    ShellState.audioY = audio.mapToItem(null, 0, audio.height / 2).y;
                    ShellState.audio = !ShellState.audio;
                }
                onEntered: ShellState.showTooltip(audio, audio.tooltip, audio.mapToItem(null, 0, audio.height / 2).y)
                onExited: ShellState.hideTooltip(audio)
            }

            MaterialIcon {
                id: audioIcon

                anchors.centerIn: parent

                animate: true
                text: Icons.getVolumeIcon(Audio.volume, Audio.muted)
                color: root.colour
                size: Appearance.font.size.iconMedium
                fill: 1
            }
        }
    }

    Component {
        id: micComp

        MaterialIcon {
            animate: true
            text: Icons.getMicIcon(Audio.sourceVolume, Audio.sourceMuted)
            color: root.colour
            size: Appearance.font.size.iconMedium
            fill: 1
        }
    }

    // Hovering names the current network, clicking opens the Wi-Fi popout
    Component {
        id: networkComp

        Item {
            id: net

            readonly property string tooltip: {
                if (Net.ethernet)
                    return "Ethernet";
                if (Net.connected)
                    return `${Net.ssid} \u00b7 ${Net.strength}%`;
                return Net.wifiEnabled ? "Not connected" : "Wi-Fi off";
            }

            implicitWidth: netIcon.implicitWidth
            implicitHeight: netIcon.implicitHeight

            onTooltipChanged: ShellState.updateTooltip(net, tooltip)

            StateLayer {
                // Square the hit area up without stretching the row
                anchors.fill: undefined
                anchors.centerIn: parent
                implicitWidth: implicitHeight
                implicitHeight: netIcon.implicitHeight + Appearance.padding.small
                radius: Appearance.rounding.full
                color: root.colour

                onClicked: {
                    ShellState.networkY = net.mapToItem(null, 0, net.height / 2).y;
                    ShellState.network = !ShellState.network;
                }
                onEntered: ShellState.showTooltip(net, net.tooltip, net.mapToItem(null, 0, net.height / 2).y)
                onExited: ShellState.hideTooltip(net)
            }

            MaterialIcon {
                id: netIcon

                anchors.centerIn: parent

                animate: true
                text: Net.ethernet ? "cable" : Net.connected ? Icons.getNetworkIcon(Net.strength) : "wifi_off"
                color: root.colour
                fill: ShellState.network ? 1 : 0
            }
        }
    }

    Component {
        id: bluetoothComp

        MaterialIcon {
            animate: true
            visible: Bt.enabled || Bt.connected.length > 0
            text: Bt.connected.length > 0 ? Icons.getBluetoothIcon(Bt.connected[0].icon ?? "") : Bt.enabled ? "bluetooth" : "bluetooth_disabled"
            color: root.colour
        }
    }

    // Hovering reports the charge level and, when UPower has an estimate, how
    // long it lasts; clicking opens the battery health popout
    Component {
        id: batteryComp

        Item {
            id: batt

            readonly property string tooltip: Batt.summary
            readonly property color colour: Batt.low ? (Colours.glass ? Colours.palette.m3onErrorContainer : Colours.palette.m3error) : root.colour

            visible: Batt.available
            implicitWidth: battIcon.implicitWidth
            implicitHeight: battIcon.implicitHeight

            onTooltipChanged: ShellState.updateTooltip(batt, tooltip)
            onVisibleChanged: if (!visible)
                ShellState.hideTooltip(batt)

            StateLayer {
                // Square the hit area up without stretching the row
                anchors.fill: undefined
                anchors.centerIn: parent
                implicitWidth: implicitHeight
                implicitHeight: battIcon.implicitHeight + Appearance.padding.small
                radius: Appearance.rounding.full
                color: batt.colour

                onClicked: {
                    ShellState.batteryY = batt.mapToItem(null, 0, batt.height / 2).y;
                    ShellState.battery = !ShellState.battery;
                }
                onEntered: ShellState.showTooltip(batt, batt.tooltip, batt.mapToItem(null, 0, batt.height / 2).y)
                onExited: ShellState.hideTooltip(batt)
            }

            MaterialIcon {
                id: battIcon

                anchors.centerIn: parent

                animate: true
                text: Icons.getBatteryIcon(Batt.percentage, Batt.charging)
                color: batt.colour
            }
        }
    }

    // Hovering counts what is waiting, clicking opens the notification history
    Component {
        id: notifsComp

        Item {
            id: notifs

            readonly property string tooltip: {
                if (Notifs.dnd)
                    return Notifs.count > 0 ? `Do not disturb \u00b7 ${Notifs.count}` : "Do not disturb";
                if (Notifs.count === 0)
                    return "No notifications";
                return Notifs.count === 1 ? "1 notification" : `${Notifs.count} notifications`;
            }

            implicitWidth: notifsIcon.implicitWidth
            implicitHeight: notifsIcon.implicitHeight

            onTooltipChanged: ShellState.updateTooltip(notifs, tooltip)

            StateLayer {
                // Square the hit area up without stretching the row
                anchors.fill: undefined
                anchors.centerIn: parent
                implicitWidth: implicitHeight
                implicitHeight: notifsIcon.implicitHeight + Appearance.padding.small
                radius: Appearance.rounding.full
                color: root.colour

                onClicked: {
                    ShellState.notifsY = notifs.mapToItem(null, 0, notifs.height / 2).y;
                    ShellState.notifs = !ShellState.notifs;
                }
                onEntered: ShellState.showTooltip(notifs, notifs.tooltip, notifs.mapToItem(null, 0, notifs.height / 2).y)
                onExited: ShellState.hideTooltip(notifs)
            }

            MaterialIcon {
                id: notifsIcon

                anchors.centerIn: parent

                animate: true
                text: Notifs.dnd ? "notifications_off" : Notifs.count > 0 ? "notifications_unread" : "notifications"
                color: root.colour
                fill: ShellState.notifs ? 1 : 0
            }
        }
    }

    // An icon that reports something on hover. Deliberately not a StateLayer:
    // its ripple and pointing cursor would promise a popout that these icons
    // don't have.
    component HoverIcon: Item {
        id: hover

        property string icon
        property color colour: root.colour
        // Rebinding this while the bubble is up updates it in place, so a
        // draining battery or a changing memory figure doesn't sit frozen
        property string tooltip
        readonly property alias hovered: hoverArea.containsMouse

        implicitWidth: glyph.implicitWidth
        implicitHeight: glyph.implicitHeight

        onTooltipChanged: ShellState.updateTooltip(hover, tooltip)
        onVisibleChanged: if (!visible)
            ShellState.hideTooltip(hover)

        MouseArea {
            id: hoverArea

            // Square the hit area up without stretching the row
            anchors.centerIn: parent
            implicitWidth: implicitHeight
            implicitHeight: glyph.implicitHeight + Appearance.padding.small

            hoverEnabled: true

            onEntered: ShellState.showTooltip(hover, hover.tooltip, hover.mapToItem(null, 0, hover.height / 2).y)
            onExited: ShellState.hideTooltip(hover)
        }

        MaterialIcon {
            id: glyph

            anchors.centerIn: parent

            animate: true
            text: hover.icon
            color: hover.colour
        }
    }
}
