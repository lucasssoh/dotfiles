import QtQuick
import QtQuick.Shapes
import "../services"

// A pane with its corners cut at 45°, fill and outline: what a rounded
// Rectangle draws instead when the theme cuts its corners (IslandStyle.cut).
// Corner sizes are given as radii, the Rectangle's own, and cut by
// IslandStyle.cutSize, so a pane matches Hyprland's windows. The
// Rectangle stays, transparent, for its children and its geometry.
Shape {
    id: pane

    property real radius: 0
    property real topLeftRadius: pane.radius
    property real topRightRadius: pane.radius
    property real bottomLeftRadius: pane.radius
    property real bottomRightRadius: pane.radius
    property color fillColor: "black"
    Behavior on fillColor { ColorAnimation { duration: 120 } }
    property real strokeWidth: 0
    property color strokeColor: "black"
    // An edge left without a line: "top", "bottom" or "".
    property string openEdge: ""
    // A notch's cut fillet of this radius (NotchStrip) joins the open
    // edge: the outline runs along it.
    property real openCut: 0

    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    antialiasing: true

    readonly property real _tl: IslandStyle.cutSize(pane.topLeftRadius)
    readonly property real _tr: IslandStyle.cutSize(pane.topRightRadius)
    readonly property real _br: IslandStyle.cutSize(pane.bottomRightRadius)
    readonly property real _bl: IslandStyle.cutSize(pane.bottomLeftRadius)
    readonly property real _h: pane.strokeWidth / 2
    // A line inset by h runs parallel to the cut: its leg grows by h(sqrt 2 - 1).
    readonly property real _k: pane._h * (Math.SQRT2 - 1)

    ShapePath {
        strokeWidth: -1
        strokeColor: "transparent"
        fillColor: pane.fillColor
        startX: pane._tl; startY: 0
        PathLine { x: pane.width - pane._tr; y: 0 }
        PathLine { x: pane.width; y: pane._tr }
        PathLine { x: pane.width; y: pane.height - pane._br }
        PathLine { x: pane.width - pane._br; y: pane.height }
        PathLine { x: pane._bl; y: pane.height }
        PathLine { x: 0; y: pane.height - pane._bl }
        PathLine { x: 0; y: pane._tl }
        PathLine { x: pane._tl; y: 0 }
    }

    // The outline, inset by half its width, clockwise from the top-left
    // corner. An open edge is left out: the line starts just after it and
    // ends just before it, past the pane's own edge.
    readonly property var _rim: {
        const h = pane._h, k = pane._k, W = pane.width, H = pane.height;
        const leg = c => c > 0 ? c + k - h : 0;
        const L = h, R = W - h, T = h, B = H - h;
        const tl = leg(pane._tl), tr = leg(pane._tr), br = leg(pane._br), bl = leg(pane._bl);
        const P = (x, y) => Qt.point(x, y);
        const top = [P(L, T + tl), P(L + tl, T), P(R - tr, T), P(R, T + tr)];
        const right = [P(R, B - br)];
        const bottom = [P(R - br, B), P(L + bl, B), P(L, B - bl)];
        // A notch's cut fillets: the line turns out along them up to the
        // open edge, in one stroke so each turn is a clean mitre. NotchStrip
        // fills them and draws the same diagonal.
        if (pane.openCut > 0 && pane.openEdge !== "") {
            const e = IslandStyle.cutSize(pane.openCut) - k;
            if (pane.openEdge === "top")
                return [P(W + e + 1, -h - 1), P(R, e)].concat(right, bottom, [P(L, e), P(-e - 1, -h - 1)]);
            return [P(-e - 1, H + h + 1), P(L, H - e)].concat(top, [P(R, H - e), P(W + e + 1, H + h + 1)]);
        }
        if (pane.openEdge === "top")
            return [P(R, -1)].concat(right, bottom, [P(L, -1)]);
        if (pane.openEdge === "bottom")
            return [P(L, H + 1)].concat(top, [P(R, H + 1)]);
        return top.concat(right, bottom, [P(L, T + tl)]);
    }
    ShapePath {
        strokeWidth: pane.strokeWidth > 0 ? pane.strokeWidth : -1
        strokeColor: pane.strokeWidth > 0 ? pane.strokeColor : "transparent"
        fillColor: "transparent"
        joinStyle: ShapePath.MiterJoin
        capStyle: ShapePath.FlatCap
        PathPolyline { path: pane._rim }
    }
}
