import QtQuick
import "../../services"
import "../../theme"
import ".."   // GlassCard/GlassChip live one level up

// One row of the Bluetooth section list. `modelData` is exactly one
// balise-src `BluetoothDevice` (dbus/bluez.rs) as JSON. Same one-action
// anatomy as BaliseNetworkRow.qml (badge / name / status / chevron):
// the row opens this device's detail page, and pair/connect/disconnect/
// forget live there. Pairing only covers the "Just Works" case (every
// set of headphones, nearly every speaker); a device that wants a passkey
// typed or a yes/no confirmed still routes its prompt to the GTK
// overlay -- see ClientCommand::BtPair in balise-src/src/ipc.rs.
Rectangle {
    id: row

    // Entrance cascade -- see RevealPop.qml. `index` is the ListView's,
    // injected because it is declared required; +2 because the section
    // list's own header and master card take the first two slots ahead of
    // any row (BaliseSectionList.qml). RevealPop caps the accumulated
    // delay, so a thirty-network list does not turn into a queue.
    required property int index
    RevealPop { item: row; index: row.index + 2 }
    required property var modelData
    signal rowActivated()

    readonly property bool connected: !!modelData.is_connected
    readonly property bool paired: !!modelData.is_paired
    readonly property color accent: DrawerTheme.accent

    width: ListView.view ? ListView.view.width : 0
    height: 58
    radius: IslandStyle.tileRadius
    CutPane {
        visible: IslandStyle.cut
        z: -1
        radius: IslandStyle.tileRadius
        fillColor: parent.rowFill
        strokeWidth: DrawerTheme.edgeWidth(row.connected ? 1 : 0)
        strokeColor: DrawerTheme.edgeColour(DrawerTheme.activeEdge)
    }

    // Same glass edge every other block in this bar now carries --
    // see GlassCard.qml. Only the block itself goes through the lens;
    // any icon tile nested inside it is left plain, or the two
    // rims would sit 4px apart and read as noise.
    // Only while this is HOVERED or ON -- asked for: the glass is a
    // state cue, not decoration, so a zone nobody is touching and
    // nothing has switched on carries no edge at all. It also means
    // the layer is allocated only for the one element in play.
    // The connected row takes the "active" veil rather than the old
    // inverted block -- same rule as the home tiles (DrawerTheme V3).
    readonly property color rowFill: row.connected
        ? (rowArea.containsMouse ? DrawerTheme.activeFillHover : DrawerTheme.activeFill)
        : (rowArea.containsMouse ? DrawerTheme.cardHover : DrawerTheme.card)
    color: IslandStyle.cut ? "transparent" : rowFill
    Behavior on color { ColorAnimation { duration: 120 } }
    // Connected: a stronger veil and a fine edge, only the disc inverts (V3).
    border.width: IslandStyle.cut ? 0 : DrawerTheme.edgeWidth(row.connected ? 1 : 0)
    CartoonGloss { active: row.connected }
    border.color: DrawerTheme.edgeColour(DrawerTheme.activeEdge)
    MouseArea {
        id: rowArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.rowActivated()
    }

    Rectangle {
        id: badge
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 32
        height: 32
        radius: width / 2
        color: row.connected ? DrawerTheme.activeDisc : DrawerTheme.cardRaised
        border.width: 0
        border.color: DrawerTheme.edgeColour()
        Text {
            anchors.centerIn: parent
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
            // ph-bluetooth-connected / ph-bluetooth, both already verified
            // in Bluetooth.qml.
            // mgc bluetooth either way: "connected" is the accent ink and
            // the tinted badge behind it, MingCute has no separate glyph.
            text: "\uEA40"
            color: ShellTheme.cartoon ? (row.connected ? DrawerTheme.activeDiscInk : ShellTheme.ink) : (row.connected ? DrawerTheme.activeDiscInk : DrawerTheme.primary)
            font.family: Fonts.iconMingcute
            font.pixelSize: 17
        }
    }

    Column {
        anchors.left: badge.right
        anchors.leftMargin: 12
        anchors.right: chevron.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
            width: parent.width
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
            text: row.modelData.name || ""
            color: row.connected ? DrawerTheme.activeInk : DrawerTheme.primary
            font.family: Fonts.ui
            font.pixelSize: 13
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
            text: {
                if (row.connected) {
                    const pct = row.modelData.battery_percentage;
                    return pct !== null && pct !== undefined ? "Connected · " + pct + "%" : "Connected";
                }
                return row.paired ? "Paired" : "Not paired";
            }
            color: row.connected ? DrawerTheme.activeInk2 : DrawerTheme.secondary
            font.family: Fonts.ui
            font.pixelSize: 12
            elide: Text.ElideRight
        }
    }

    Text {
        id: chevron
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        text: "›"
        color: row.connected
            ? Qt.rgba(DrawerTheme.activeInk.r, DrawerTheme.activeInk.g, DrawerTheme.activeInk.b, rowArea.containsMouse ? 0.6 : 0.3)
            : DrawerTheme.ink(rowArea.containsMouse ? 0.6 : 0.3)
        font.family: Fonts.ui
        font.pixelSize: 17
        Behavior on color { ColorAnimation { duration: 120 } }
    }
}
