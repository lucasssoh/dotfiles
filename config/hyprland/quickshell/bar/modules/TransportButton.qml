import QtQuick
import "../theme"
import "../services"

// One transport control. Bare glyph, no chrome at rest -- the card it
// sits on is already a surface, and stacking a second one per button
// would turn a two-line row into a control panel. The hover disc is
// what makes it read as pressable, and it only exists while the
// pointer is on it.
//
// Phosphor FILL, not the Bold outline the bar's own icons use: at
// 15px a hollow triangle and a hollow pair of bars lose their inside,
// and transport symbols are read by silhouette. Checked against both
// weights at size before picking.
Item {
    id: tb
    required property string glyph
    property int glyphSize: 15
    signal triggered()

    width: 30
    height: 30
    // Not `opacity`: that would fade the hover disc too on the frame
    // where a player gains the capability mid-hover. Only the glyph
    // dims, the geometry never moves -- a player losing canGoNext
    // must not reflow the row.
    enabled: true

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: ShellTheme.cartoon ? (tb.enabled ? ShellTheme.highlight : DrawerTheme.cardRaised) : DrawerTheme.cardHover
        border.width: DrawerTheme.edgeWidth()
        border.color: DrawerTheme.edgeColour()
        opacity: ShellTheme.cartoon ? 1 : ((tb.enabled && hover.containsMouse) ? 1 : 0)
        Behavior on opacity { NumberAnimation { duration: 110 } }

        // GlassChip, not GlassCard: this disc is 30px and a 7px band
        // would be most of its radius. It fades in and out with the
        // disc it edges (the layer follows `opacity`, and drops out
        // entirely at 0), so the transport buttons still show
        // nothing at rest -- the glass appears with the hover, it
        // does not put a permanent ring on every button.
    }

    Text {
        anchors.centerIn: parent
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        text: tb.glyph
        color: ShellTheme.cartoon ? ShellTheme.ink
             : (!tb.enabled ? DrawerTheme.ink(0.22)
                : hover.containsMouse ? DrawerTheme.accent : DrawerTheme.primary)
        Behavior on color { ColorAnimation { duration: 110 } }
        font.family: Fonts.iconMingcute
        font.pixelSize: tb.glyphSize
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        enabled: tb.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: tb.triggered()
    }
}
