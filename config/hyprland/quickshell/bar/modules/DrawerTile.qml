import QtQuick
import "../theme"
import "../services"
import "balise"   // RevealPop

// The square-ish toggle card used in a drawer's tile grid: icon badge,
// bold title, quiet status line under it, whole card clickable.
//
// Extracted verbatim from BaliseHome.qml's own `component Tile` when
// PowerHome.qml became the third drawer on toolsIsland and needed the
// same card for its charge-limit and power-profile controls. BaliseHome
// now aliases this (`component Tile: DrawerTile {}`) rather than keeping
// its own copy, so its call sites are untouched and the two drawers can
// never drift into two subtly different cards -- the same argument
// SystemStats.qml's header makes for centralizing the samplers.
//
// The one change made in the move: `accent` is a property here, defaulted
// to DrawerTheme.accent, where the inline version reached out to BaliseHome's own
// `root.accent` (which was itself `DrawerTheme.accent`). Same color, no call site
// affected, and a drawer that wants a different one can now say so.
Rectangle {
    id: tile

    property int revealIndex: 0
    RevealPop { item: tile; index: tile.revealIndex }
    CartoonGloss { active: tile.active }

    property string title: ""
    property string status: ""
    property string glyph: ""
    property string glyphFont: Fonts.iconMingcute   // see DrawerIconBadge
    property bool active: false
    // Optional signal strength beside the title, 0-4 bars; -1 = none.
    // Balise's wide Wi-Fi tile uses it.
    property int signalBars: -1
    property color accent: DrawerTheme.accent
    // The cartoon fill when on: Wi-Fi, Bluetooth, power and display each
    // take their own accent of the palette.
    property color pastel: DrawerTheme.accent
    signal activated()
    // Right-click opens this tile's section list (WiFi/Bluetooth in
    // Balise); a tile with no second action routes both to the same
    // place, or leaves this unconnected.
    signal activatedSecondary()

    radius: IslandStyle.tileRadius
    CutPane {
        visible: IslandStyle.cut
        z: -1
        radius: IslandStyle.tileRadius
        fillColor: parent.tileFill
        strokeWidth: DrawerTheme.edgeWidth(tile.active ? 1 : 0)
        strokeColor: DrawerTheme.edgeColour(DrawerTheme.activeEdge)
    }

    // Same glass edge every other block in this bar now carries -- see
    // GlassCard.qml. Only while this is HOVERED or ON: the glass is a
    // state cue, not decoration, so a zone nobody is touching and nothing
    // has switched on carries no edge at all. It also means the layer is
    // allocated only for the one element in play.
    // "On" needs real contrast at rest, not just a tinted icon/status --
    // a faint accent-tinted fill plus an accent border, subtle enough to
    // still read as a card rather than a solid switch. Hover darkens or
    // brightens slightly from whichever base it is already in.
    // HyperOS pass: flat, no rim, and "on" is an INVERSION -- the whole
    // tile turns to the primary ink with its text and glyph cut out in
    // the inverse one, the way HyperOS control-centre tiles light up and
    // the way the bar's active workspace already reads. Hover is a small
    // step in the same direction on either side.
    readonly property color tileFill: DrawerTheme.tileFill(tile.active, mouseArea.containsMouse, tile.pastel)
    color: IslandStyle.cut ? "transparent" : tileFill
    Behavior on color { ColorAnimation { duration: 120 } }
    // On: a stronger veil and a fine edge, not a block of `on` (V3).
    border.width: IslandStyle.cut ? 0 : DrawerTheme.edgeWidth(tile.active ? 1 : 0)
    border.color: DrawerTheme.edgeColour(DrawerTheme.activeEdge)
    readonly property color fg: tile.active ? DrawerTheme.activeInk : DrawerTheme.primary

    // Vertically centered rather than top-anchored with a fixed margin:
    // tiles differ in whether they carry a status line, and centering
    // makes both cases sit correctly without hand-tuning a height per
    // tile. Anchored on BOTH sides, not just the left -- `elide` needs a
    // real width to work against, and without one a long value (a 30-char
    // SSID) runs past the tile's edge instead of ellipsizing.
    Column {
        id: tileText
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        // The glyph sits in its own rounded-square badge rather than
        // floating bare above the label. Moved out to
        // DrawerIconBadge.qml when BaliseHome's SYSTEM rows needed the
        // same badge -- see that file.
        DrawerIconBadge {
            glyph: tile.glyph
            glyphFont: tile.glyphFont
            active: tile.active
            accent: ShellTheme.cartoon ? tile.pastel : tile.accent
        }
        // Title and status as their own tight pair: the outer 8 is the
        // badge's breathing room, too loose between two lines of text.
        Column {
            width: tileText.width
            spacing: 2
        Row {
            width: tileText.width
            spacing: 6
            Text {
                id: titleText
                width: Math.min(implicitWidth, tileText.width - (bars.visible ? bars.width + 6 : 0))
                renderType: Text.NativeRendering
                font.hintingPreference: Font.PreferNoHinting
                text: tile.title
                color: tile.fg
                font.family: Fonts.ui
                font.pixelSize: 13
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Row {
                id: bars
                visible: tile.signalBars >= 0
                anchors.bottom: titleText.baseline
                anchors.bottomMargin: -1
                spacing: 2
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 3
                        height: 4 + index * 2.5
                        radius: 1
                        color: tile.fg
                        opacity: index < tile.signalBars ? 1 : 0.3
                    }
                }
            }
        }
        Text {
            width: tileText.width
            visible: tile.status !== ""
            renderType: Text.NativeRendering
            font.hintingPreference: Font.PreferNoHinting
            text: tile.status
            color: tile.active ? DrawerTheme.activeInk2 : DrawerTheme.secondary
            font.family: Fonts.ui
            font.pixelSize: 12
            elide: Text.ElideRight
        }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) tile.activatedSecondary();
            else tile.activated();
        }
    }
}
