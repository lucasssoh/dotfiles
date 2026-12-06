import QtQuick
import "../theme"
import "../services"

// The edge of a glass pane, drawn over it: a hairline rim all round and
// a brighter line just inside the top, where the light catches. Replaces
// the convex GlassLens on the panes (asked for: lighter, "exactement comme
// dans la maquette"); the lens is still what the cards in the central
// island wear.
//
// Fill its pane and give it the pane's radii, per corner.
//
// By default the edge is one even line (`even`). With `even: false` it
// is lit from above instead: the brighter top line (`highlight`) and, with
// `fade: true`, a rim bright at the top that is gone before the bottom.
Item {
    id: edge

    property real radius: 0
    property real topLeftRadius: edge.radius
    property real topRightRadius: edge.radius
    property real bottomLeftRadius: edge.radius
    property real bottomRightRadius: edge.radius
    property bool highlight: true
    property bool sideHighlight: true
    property bool fade: false
    // One even rim, the same line on all four sides: no top light, no
    // fade down the sheets. Asked for over the old lit-from-above edge,
    // whose top read twice as thick as its sides and bottom.
    property bool even: true
    // The rim and the top light, overridable: the island panes are dark
    // in both modes, so they keep the dark rim -- the light-mode white
    // (65% and 80%) drew a glaring border around them ("une bordure
    // blanche bizarre qui n'est pas censé être là").
    property color rimColor: DrawerTheme.paneRim
    property color highlightColor: DrawerTheme.paneHighlight
    // A pane flush against the screen: "top" or "bottom" draws no rim along
    // that edge, nor along the sides for `openCut` px from it (a notch's
    // fillets carry the line there instead).
    property string openEdge: ""
    property real openCut: 0

    anchors.fill: parent

    // The faded rim, in plain Rectangles: a Shape with a gradient fill did
    // the same in one piece, but CurveRenderer prepared it on the CPU
    // when the sheet was created, right as its slide began, and the
    // first frames stuttered. The rim is whole down to 20% of the height
    // (the top corners with it, their radii are far shorter than that),
    // then each side is a 1px line fading out by 85%.
    Item {
        visible: edge.fade && !edge.even && !ShellTheme.cartoon
        width: edge.width
        height: Math.round(edge.height * 0.2)
        clip: true

        Rectangle {
            width: edge.width
            height: edge.height
            color: "transparent"
            topLeftRadius: edge.topLeftRadius
            topRightRadius: edge.topRightRadius
            bottomLeftRadius: edge.bottomLeftRadius
            bottomRightRadius: edge.bottomRightRadius
            border.width: DrawerTheme.edgeWidth(1)
            border.color: edge.rimColor
        }
    }
    Repeater {
        model: edge.fade && !edge.even && !ShellTheme.cartoon ? [0, edge.width - 1] : []

        Rectangle {
            required property real modelData
            x: modelData
            y: Math.round(edge.height * 0.2)
            width: 1
            height: Math.round(edge.height * 0.65)
            gradient: Gradient {
                GradientStop { position: 0.0; color: edge.rimColor }
                GradientStop { position: 1.0; color: DrawerTheme.clear(edge.rimColor) }
            }
        }
    }

    Item {
        visible: !edge.fade || edge.even || ShellTheme.cartoon
        readonly property real cut: edge.openEdge !== "" ? edge.openCut : 0
        // Past the open edge by more than the line, so it falls outside.
        readonly property real spill: edge.openEdge !== "" ? rim.border.width + 1 : 0
        y: edge.openEdge === "top" ? cut : 0
        width: edge.width
        height: Math.max(0, edge.height - cut)
        clip: edge.openEdge !== ""

        Rectangle {
            id: rim
            y: edge.openEdge === "top" ? -parent.cut - parent.spill : 0
            width: edge.width
            height: edge.height + parent.spill
            color: "transparent"
            topLeftRadius: edge.topLeftRadius
            topRightRadius: edge.topRightRadius
            bottomLeftRadius: edge.bottomLeftRadius
            bottomRightRadius: edge.bottomRightRadius
            border.width: DrawerTheme.edgeWidth(1)
            border.color: edge.rimColor
        }
    }

    // The top light: a second ring one pixel in, kept to the top band so
    // it fades out down the corners instead of tracing the whole pane.
    Item {
        id: topLight
        visible: edge.highlight && !edge.even && !ShellTheme.cartoon
        x: 1
        y: 1
        width: Math.max(0, edge.width - 2)
        height: Math.max(0, Math.min(edge.height - 2, Math.max(edge.topLeftRadius, edge.topRightRadius, 12)))
        clip: true

        Rectangle {
            width: parent.width
            height: Math.max(0, edge.height - 2)
            color: "transparent"
            topLeftRadius: Math.max(0, edge.topLeftRadius - 1)
            topRightRadius: Math.max(0, edge.topRightRadius - 1)
            bottomLeftRadius: Math.max(0, edge.bottomLeftRadius - 1)
            bottomRightRadius: Math.max(0, edge.bottomRightRadius - 1)
            border.width: 1
            border.color: edge.highlightColor
        }
    }
    // ...and on down the sides as a 1 px line easing out to nothing: the
    // band alone stopped on a hard cut where each corner meets its side,
    // plain to see on the light glass. The corner's arc is vertical by the
    // band's bottom, so the line takes over from it seamlessly. It stops
    // where the bottom corner starts to curve in: on a pill (radius half
    // the height) there is no straight side at all, and a line run on
    // down stood out past the curve, a stray stroke beside the pane.
    Repeater {
        model: edge.highlight && edge.sideHighlight && !edge.even && !ShellTheme.cartoon ? [1, edge.width - 2] : []

        Rectangle {
            required property real modelData
            readonly property real bottomRadius: Math.max(1, modelData < edge.width / 2 ? edge.bottomLeftRadius : edge.bottomRightRadius)
            x: modelData
            y: 1 + topLight.height
            width: 1
            height: Math.max(0, Math.min(edge.height - bottomRadius - y, Math.max(24, edge.height * 0.35)))
            gradient: Gradient {
                GradientStop { position: 0.0; color: edge.highlightColor }
                GradientStop { position: 1.0; color: DrawerTheme.clear(edge.highlightColor) }
            }
        }
    }
}
