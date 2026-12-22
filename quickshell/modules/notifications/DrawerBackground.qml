//
// The background of the notification drawer (see Popups), following its size.
//
// Apart from the cards so that ShellWindow can draw it in one item with the
// frame: the two overlap, and in glass two translucent fills would show the
// overlap as a darker seam. So it paints opaque and the pair is faded together.
//
import QtQuick
import QtQuick.Shapes
import qs.components
import qs.services

Shape {
    id: root

    // The drawer this sits behind. Must share this item's coordinates.
    required property Popups popups

    // Reaches up over the top border, right over the right one and left by one
    // fillet. Sized from the drawer rather than from itself: a Shape reading its
    // own size in its path is a binding loop. The radius also shrinks with the
    // drawer's width, or a drawer narrower than two fillets would draw its
    // bottom corners crossed over.
    readonly property real r: Math.min(popups.rounding, popups.height / 2, popups.drawerWidth / 2)
    readonly property real edgeLeft: popups.rounding + popups.width - popups.drawerWidth
    readonly property real edgeRight: popups.rounding + popups.width
    readonly property real edgeTop: popups.borderTop
    readonly property real edgeBottom: popups.borderTop + popups.height

    x: popups.x - popups.rounding
    y: popups.y - popups.borderTop
    width: popups.width + popups.rounding + popups.borderRight
    height: popups.height + popups.borderTop + popups.rounding

    visible: popups.visible && popups.height > 0 && popups.drawerWidth > 0
    preferredRendererType: Shape.CurveRenderer
    antialiasing: true

    ShapePath {
        fillColor: Colours.palette.m3surface
        strokeWidth: 0
        strokeColor: "transparent"

        // Starts inside the top border, one fillet left of the drawer
        startX: root.edgeLeft - root.r
        startY: 0

        PathLine {
            x: root.edgeLeft - root.r
            y: root.edgeTop
        }

        // Concave: the top border curving down into the drawer's left edge
        PathArc {
            x: root.edgeLeft
            y: root.edgeTop + root.r
            radiusX: root.r
            radiusY: root.r
        }

        PathLine {
            x: root.edgeLeft
            y: root.edgeBottom - root.r
        }

        // Convex: the drawer's one free corner
        PathArc {
            x: root.edgeLeft + root.r
            y: root.edgeBottom
            radiusX: root.r
            radiusY: root.r
            direction: PathArc.Counterclockwise
        }

        PathLine {
            x: root.edgeRight - root.r
            y: root.edgeBottom
        }

        // Concave: the drawer's bottom edge curving down into the right border
        PathArc {
            x: root.edgeRight
            y: root.edgeBottom + root.r
            radiusX: root.r
            radiusY: root.r
        }

        // Back up through the right border and along the top one, which the
        // frame already paints
        PathLine {
            x: root.width
            y: root.edgeBottom + root.r
        }

        PathLine {
            x: root.width
            y: 0
        }

        PathLine {
            x: root.edgeLeft - root.r
            y: 0
        }

        Behavior on fillColor {
            CAnim {}
        }
    }

    // The frame's edge line, carried round the part of the outline above that
    // shows: from fillet to fillet, not the runs inside the borders. Half a
    // pixel into the drawer, which is where the frame's own line meets it.
    ShapePath {
        fillColor: "transparent"
        strokeColor: Colours.glassEdge
        strokeWidth: Colours.glass ? 1 : -1
        capStyle: ShapePath.FlatCap

        startX: root.edgeLeft - root.r
        startY: root.edgeTop - 0.5

        PathArc {
            x: root.edgeLeft + 0.5
            y: root.edgeTop + root.r
            radiusX: root.r + 0.5
            radiusY: root.r + 0.5
        }

        PathLine {
            x: root.edgeLeft + 0.5
            y: root.edgeBottom - root.r
        }

        PathArc {
            x: root.edgeLeft + root.r
            y: root.edgeBottom - 0.5
            radiusX: Math.max(0, root.r - 0.5)
            radiusY: Math.max(0, root.r - 0.5)
            direction: PathArc.Counterclockwise
        }

        PathLine {
            x: root.edgeRight - root.r
            y: root.edgeBottom - 0.5
        }

        PathArc {
            x: root.edgeRight + 0.5
            y: root.edgeBottom + root.r
            radiusX: root.r + 0.5
            radiusY: root.r + 0.5
        }
    }
}
