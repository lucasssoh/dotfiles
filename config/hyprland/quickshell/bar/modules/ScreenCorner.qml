import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "../services"

// One rounded corner of a screen: a black square with a quarter circle
// cut out, laid over the desktop so the panel reads with the silhouette
// of a phone's screen instead of a sharp rectangle.
//
// Above everything: on the Overlay layer, fullscreen windows included,
// and ordered over the other Overlay surfaces (Sesame, Liseuse's picker,
// fuzzel, the raised bar) by an `order` rule in hypr/windowrules.lua,
// even when they map after it. Drawn once and never repainted; it takes
// no input (empty mask), reserves no space and is not animated (no_anim
// in the same rule).
PanelWindow {
    id: root

    // "topLeft", "topRight", "bottomLeft" or "bottomRight".
    required property string corner

    readonly property bool atTop: corner === "topLeft" || corner === "topRight"
    // Away from the bar, concentric with the windows (IslandStyle's
    // outerRadius). On the bar's side the bar fills the corner: it takes
    // the bar's own curve, half its height, like a notch's S.
    readonly property bool barSide: root.atTop !== BarPosition.bottom
    readonly property int radius: Math.round(root.barSide ? IslandStyle.barCurve : IslandStyle.outerRadius)
    readonly property bool atLeft: corner === "topLeft" || corner === "bottomLeft"

    anchors {
        top: root.atTop
        bottom: !root.atTop
        left: root.atLeft
        right: !root.atLeft
    }
    // `none` in bar.json: square screen corners, nothing to draw.
    visible: root.radius > 0
    implicitWidth: root.radius
    implicitHeight: root.radius
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-corner"
    mask: Region { width: 0; height: 0 }
    color: "transparent"

    // A theme that cuts its corners (IslandStyle.cut): a straight cut of
    // the same depth instead of the arc.
    Shape {
        visible: IslandStyle.cut
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            id: cutPath
            readonly property real r: root.radius
            readonly property real c: IslandStyle.cutSize(r)
            readonly property real cx: root.atLeft ? 0 : r
            readonly property real cy: root.atTop ? 0 : r
            fillColor: "black"
            strokeColor: "transparent"
            startX: cx
            startY: cy
            PathLine { x: root.atLeft ? cutPath.c : cutPath.r - cutPath.c; y: cutPath.cy }
            PathLine { x: cutPath.cx; y: root.atTop ? cutPath.c : cutPath.r - cutPath.c }
            PathLine { x: cutPath.cx; y: cutPath.cy }
        }
    }

    Shape {
        visible: !IslandStyle.cut
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        // Traced from the screen's own corner: along one edge, back along
        // the other, and the arc between them bulging towards that corner.
        ShapePath {
            readonly property real r: root.radius
            readonly property real cx: root.atLeft ? 0 : r
            readonly property real cy: root.atTop ? 0 : r
            fillColor: "black"
            strokeColor: "transparent"
            startX: cx
            startY: cy
            PathLine { x: root.atLeft ? root.radius : 0; y: root.atTop ? 0 : root.radius }
            PathArc {
                x: root.atLeft ? 0 : root.radius
                y: root.atTop ? root.radius : 0
                radiusX: root.radius
                radiusY: root.radius
                direction: (root.atLeft === root.atTop) ? PathArc.Counterclockwise : PathArc.Clockwise
            }
            PathLine { x: root.atLeft ? 0 : root.radius; y: root.atTop ? 0 : root.radius }
        }
    }
}
