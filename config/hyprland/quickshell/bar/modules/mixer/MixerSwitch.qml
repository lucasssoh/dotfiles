import QtQuick
import "../../theme"
import "../../services"
import ".."   // CutPane

// The bar's switch. Same 40x22 track and 18px thumb BaliseSectionList's
// master toggle and NotificationCenter's DND button both draw, lifted into
// a file rather than copied a third time -- "every switch in this bar is
// literally the same control" is the rule those two already follow, and a
// third hand-rolled copy is how that stops being true.
//
// Deliberately NOT re-pointed at the other two: they are inside a row that
// is itself the click target, so their MouseArea covers the whole card.
// This one is a control of its own in a header.
Item {
    id: sw

    property bool checked: false
    property color accent: DrawerTheme.accent
    signal toggled(bool value)

    implicitWidth: 40
    implicitHeight: 22

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: sw.checked ? sw.accent : DrawerTheme.ink(0.18)
        border.width: DrawerTheme.edgeWidth()
        border.color: DrawerTheme.edgeColour()
        Behavior on color { ColorAnimation { duration: 120 } }

        Rectangle {
            CutPane {
                visible: IslandStyle.cut
                z: -1
                radius: parent.radius
                fillColor: parent.cutFill
                strokeWidth: parent.cutStroke
                strokeColor: parent.border.color
            }
            width: 18
            height: 18
            radius: IslandStyle.round(9)
            readonly property color cutFill: DrawerTheme.onInk
            color: IslandStyle.cut ? "transparent" : cutFill
            readonly property real cutStroke: DrawerTheme.edgeWidth()
            border.width: IslandStyle.cut ? 0 : cutStroke
            border.color: DrawerTheme.edgeColour()
            anchors.verticalCenter: parent.verticalCenter
            x: sw.checked ? parent.width - width - 2 : 2
            Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
    }

    MouseArea {
        anchors.fill: parent
        // The track is 22px tall in a section header; a few pixels of slack
        // makes it a comfortable target without changing anything drawn.
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: sw.toggled(!sw.checked)
    }
}
