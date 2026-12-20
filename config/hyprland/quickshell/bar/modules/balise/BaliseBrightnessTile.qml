import QtQuick
import "../../theme"
import "../../services"
import ".."   // CutPane

// Brightness as a tall tile beside the connectivity grid -- the HyperOS
// control-centre column (the "tuile verticale" of the mockups). Same
// gauge as BaliseScreenRow's, turned upright: the fill rises from the
// bottom and IS the handle, with a straight top edge (the level; a round
// end melted into the track at low levels) that only rounds as it reaches
// the top. The sun sits in the bottom disc the fill never shrinks below,
// the percentage at the top.
//
// Drag or scroll to set, through OsdState.setBrightness (brightnessctl,
// one call in flight); OsdState.brightness, which the keys also keep
// current, is what it shows. HDR locks it: greyed, "HDR", no input.
//
// On an external screen (`external`, a LueurState display) the same tile
// sets the screen's own brightness over DDC/CI through Lueur instead, and
// HDR does not lock it.
Rectangle {
    id: tile

    property bool hdrActive: false
    property int revealIndex: 0
    property var external: null

    RevealPop { item: tile; index: tile.revealIndex }

    readonly property bool locked: tile.hdrActive && !tile.external
    readonly property real level: tile.external ? (tile.external.brightness || 0) / 100 : OsdState.brightness

    function setLevel(v) {
        const clamped = Math.max(0, Math.min(1, v));
        if (tile.external) LueurState.set(tile.external.id, "brightness", Math.round(clamped * 100));
        else OsdState.setBrightness(clamped);
    }

    radius: IslandStyle.tileRadius
    color: IslandStyle.cut ? "transparent" : DrawerTheme.cardRaised
    CutPane {
        visible: IslandStyle.cut
        z: -1
        radius: tile.radius
        fillColor: DrawerTheme.cardRaised
    }
    // Cartoon: inked like the tiles beside it, filled with the theme's
    // sun colour, and a line of ink on the level's surface.
    readonly property real ink: ShellTheme.outline
    readonly property color fillColour: ShellTheme.cartoon ? ShellTheme.highlight : DrawerTheme.on

    Connections {
        target: BaliseState
        function onPanelOpenChanged() {
            if (!BaliseState.panelOpen) return;
            if (tile.external) LueurState.refresh();
            else OsdState.readBrightness();
        }
    }
    Component.onCompleted: if (!tile.external) OsdState.readBrightness()

    // The fill is a FULL tile-shaped rectangle in the fill colour, of
    // which only the bottom slice shows -- the clip is the level. That
    // makes it exactly the tile's shape cut by a straight line: the
    // bottom corners follow the tile's own curve at every level (at 1% a
    // thin sliver hugging it, not a square-cornered bar), and the top
    // corners appear by themselves as the slice reaches the top. The
    // previous per-corner radii shrank the bottom ones toward 0 at low
    // levels while the top ones behaved, which is the asymmetry asked
    // about. Strictly proportional: 1% is 1% of the height.
    Item {
        id: fill
        anchors.bottom: parent.bottom
        width: parent.width
        height: tile.locked ? 0 : parent.height * Math.max(0, Math.min(1, tile.level))
        clip: true
        Behavior on height { enabled: !drag.pressed; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        // Inside the outline, on the radius it draws inward: at the same
        // size its antialiased edge showed past the ink at the corners.
        Rectangle {
            x: tile.ink
            anchors.bottom: parent.bottom
            anchors.bottomMargin: tile.ink
            width: tile.width - 2 * tile.ink
            height: tile.height - 2 * tile.ink
            radius: Math.max(0, tile.radius - tile.ink)
            color: IslandStyle.cut ? "transparent" : tile.fillColour
            CutPane {
                visible: IslandStyle.cut
                radius: Math.max(0, tile.radius - tile.ink)
                fillColor: tile.fillColour
            }
        }
        // The surface, under the outline's own top and bottom.
        Rectangle {
            visible: tile.ink > 0 && fill.height > tile.ink && fill.height < tile.height - tile.ink
            width: parent.width
            height: tile.ink
            color: ShellTheme.outlineColour
        }
    }

    // Over the fill, so the level never paints across it.
    Rectangle {
        anchors.fill: parent
        visible: tile.ink > 0
        radius: tile.radius
        color: "transparent"
        border.width: IslandStyle.cut ? 0 : tile.ink
        border.color: DrawerTheme.edgeColour()
        z: 1
        CutPane {
            visible: IslandStyle.cut
            radius: tile.radius
            fillColor: "transparent"
            strokeWidth: tile.ink
            strokeColor: DrawerTheme.edgeColour()
        }
    }

    Text {
        id: sun
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - 14 - height
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        text: ""   // mgc sun
        // Dark while the fill covers it, light on the bare track below it.
        color: tile.locked ? DrawerTheme.secondary
             : (fill.height >= tile.height - sun.y ? DrawerTheme.onInk : DrawerTheme.primary)
        font.family: Fonts.iconMingcute
        font.pixelSize: 20
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 12
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        text: tile.locked ? "HDR" : Math.round(tile.level * 100)
        // On the dark track, or on the white fill once it reaches the top.
        color: tile.locked ? DrawerTheme.secondary
             : (fill.height > parent.height - 36 ? DrawerTheme.onInk : DrawerTheme.primary)
        font.family: Fonts.ui
        font.pixelSize: 13
        font.weight: Font.Medium
        font.features: { "tnum": 1 }
    }

    MouseArea {
        id: drag
        anchors.fill: parent
        enabled: !tile.locked
        cursorShape: tile.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
        function apply(my) { tile.setLevel((height - my) / height); }
        onPressed: (m) => apply(m.y)
        onPositionChanged: (m) => { if (pressed) apply(m.y); }
        onWheel: (w) => tile.setLevel(tile.level + (w.angleDelta.y > 0 ? 0.05 : -0.05))
    }
}
