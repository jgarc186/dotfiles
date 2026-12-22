//
// Notification popups, as a drawer that grows out of the frame's top-right
// corner.
//
// The drawer is painted in the frame's own colour and joined to it by concave
// fillets where it meets the top and right borders, so it doesn't read as a
// window floating over the corner: the frame itself bulges out to hold the
// cards. Caelestia gets that melt from an SDF plugin; for a single drawer
// hanging off two straight edges, one path drawn round it does the same job.
// That background is DrawerBackground.qml, drawn with the frame rather than
// here; this is the cards, and the geometry it follows.
//
// Cards move sideways, in and out of the right border. A new one's place in the
// column opens (pushing any below it down) while the card slides in from the
// right; a closing one slides back out to the right, and only then does its
// place close up. The drawer is as wide as its furthest-out card, so the first
// card brings the drawer out of the border with it and the last one takes it
// back in - an empty drawer never drops down from the top edge.
//
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components
import qs.config
import qs.services

Item {
    id: root

    // How far the frame reaches past the drawer's top and right edges, so the
    // background can overlap it rather than butt up against it. Read by
    // DrawerBackground, along with `rounding` and `drawerWidth`.
    required property real borderTop
    required property real borderRight

    readonly property int padding: Appearance.padding.medium
    // The frame's inner corner radius, so the fillets match the corner they
    // replace
    readonly property real rounding: Config.border.rounding

    // How far out of the right border the drawer reaches, 0-1: as far as its
    // furthest-out card. Below 1 only while the first card is coming in or the
    // last one going; with any card settled it is the full width.
    readonly property real extent: {
        let furthest = 0;
        for (const child of column.children) {
            const slot = child as Slot;
            if (slot)
                furthest = Math.max(furthest, slot.slide);
        }
        return Math.min(1, furthest);
    }
    readonly property real drawerWidth: width * extent

    // Gap below the last card. Animated on its own, since it appears with the
    // first card and goes with the last, and a snap there undoes the illusion.
    property real bottomPad: column.implicitHeight > 0 ? padding : 0

    implicitWidth: Config.notifs.width + padding * 2
    implicitHeight: column.implicitHeight + bottomPad

    Behavior on bottomPad {
        Anim {
            type: Anim.Emphasized
        }
    }

    // Clipped at the drawer's right edge, which is the right border's inner
    // edge: a card sliding out disappears under the border rather than over it
    Item {
        anchors.fill: parent
        clip: true

        Column {
            id: column

            width: parent.width

            Repeater {
                // A ScriptModel so that a new popup inserts one delegate rather
                // than rebuilding the lot, which would restart every card's
                // entrance at once
                model: ScriptModel {
                    values: [...Notifs.popups]
                }

                Slot {}
            }
        }
    }

    // A card plus the gap above it. `reveal` is how much of its place in the
    // column is open, `slide` how far out of the right border the card is.
    component Slot: Item {
        id: slot

        required property Notifs.Notif modelData

        property real reveal: 0
        property real slide: 0

        width: column.width
        implicitHeight: (card.implicitHeight + root.padding) * reveal
        clip: true

        Component.onCompleted: {
            // Into an empty drawer, which has no width yet: its place can open
            // at once, unseen, so the card and the drawer only move sideways
            if (root.extent === 0)
                reveal = 1;
            openAnim.start();
        }

        Connections {
            target: slot.modelData

            function onPopupChanged(): void {
                if (slot.modelData.popup) {
                    closeAnim.stop();
                    openAnim.start();
                } else {
                    openAnim.stop();
                    closeAnim.start();
                }
            }
        }

        // The place opens while the card is on its way in. Decelerating with
        // no overshoot: past 1, the card would be cut off by the drawer's left
        // edge.
        ParallelAnimation {
            id: openAnim

            Anim {
                target: slot
                property: "reveal"
                to: 1
                type: Anim.Emphasized
            }

            Anim {
                target: slot
                property: "slide"
                to: 1
                duration: Appearance.anim.durations.expressiveDefaultSpatial
                easing.bezierCurve: Appearance.anim.curves.emphasizedDecel
            }
        }

        // Out to the right first, accelerating so it is drawn into the border
        // rather than eased away, and then the gap it left closes
        SequentialAnimation {
            id: closeAnim

            Anim {
                target: slot
                property: "slide"
                to: 0
                duration: Appearance.anim.durations.normal
                easing.bezierCurve: Appearance.anim.curves.emphasizedAccel
            }

            Anim {
                target: slot
                property: "reveal"
                to: 0
                type: Anim.Emphasized
            }

            ScriptAction {
                script: Notifs.absorbed(slot.modelData)
            }
        }

        NotificationCard {
            id: card

            x: root.padding + root.width * (1 - slot.slide)
            y: root.padding
            width: parent.width - root.padding * 2

            notif: slot.modelData
            inDrawer: true
        }
    }
}
