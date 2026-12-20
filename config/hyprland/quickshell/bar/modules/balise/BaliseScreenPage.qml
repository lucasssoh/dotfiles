import QtQuick
import Qt5Compat.GraphicalEffects
import "../../theme"
import "../../services"
import ".."

// An external screen's own settings, over DDC/CI through Lueur (see
// services/LueurState.qml): brightness, warmth, colour preset, and turning
// it off. No input switch: picking another input would take the screen
// away from this machine, and the page with it. Opened from the screen's row on Balise's home page; only
// what the screen announces is shown.
//
// Warmth lowers the screen's own blue gain (and a little green), so it
// only shows where the screen reports its gains.
Item {
    id: root

    property var screen: null
    signal backRequested()

    // The page's whole natural height, header included: BaliseHome.qml
    // grows the island to it, as for the other detail pages.
    implicitHeight: headerRow.height + body.anchors.topMargin + layout.implicitHeight

    readonly property string sid: root.screen ? root.screen.id : ""

    function options(list) {
        return (list || []).map((v) => ({ value: v, label: v }));
    }

    Item {
        id: headerRow
        RevealPop { item: headerRow; index: 0 }
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 30

        Rectangle {
            CutPane {
                visible: IslandStyle.cut
                z: -1
                radius: parent.radius
                fillColor: parent.cutFill
                strokeWidth: parent.cutStroke
                strokeColor: parent.border.color
            }
            id: backBtn
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 28
            height: 28
            radius: IslandStyle.round(9)
            readonly property color cutFill: backArea.containsMouse ? DrawerTheme.cardRaised : DrawerTheme.card
            color: IslandStyle.cut ? "transparent" : cutFill
            readonly property real cutStroke: DrawerTheme.edgeWidth()
            border.width: IslandStyle.cut ? 0 : cutStroke
            border.color: DrawerTheme.edgeColour()
            Behavior on color { ColorAnimation { duration: 120 } }

            Text {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -1
                renderType: Text.QtRendering
                font.hintingPreference: Font.PreferNoHinting
                text: "‹"
                color: DrawerTheme.primary
                font.family: Fonts.ui
                font.pixelSize: 17
                font.weight: Font.Medium
            }
            MouseArea {
                id: backArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.backRequested()
            }
        }

        Text {
            anchors.left: backBtn.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
            text: root.screen ? root.screen.name : ""
            color: DrawerTheme.primary
            font.family: Fonts.ui
            font.pixelSize: 17
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
    }

    Flickable {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: headerRow.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: 14
        contentWidth: body.width
        contentHeight: layout.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 3000
        clip: true

        layer.enabled: body.contentHeight > body.height
        layer.effect: OpacityMask { maskSource: bodyMask }

        ScrollFadeMask {
            id: bodyMask
            view: body
            width: body.width
            height: body.height
        }

        Column {
            id: layout
            x: 0
            width: body.width
            spacing: 8

            Label { text: "Brightness"; visible: brightGauge.visible }
            Gauge {
                id: brightGauge
                revealIndex: 1
                visible: !!root.screen && root.screen.brightness !== null && root.screen.brightness !== undefined
                level: root.screen ? (root.screen.brightness || 0) / 100 : 0
                glyph: "\uF408"   // mgc sun
                showValue: true
                onMoved: (v) => LueurState.set(root.sid, "brightness", v)
            }

            Label { text: "Warmth"; visible: warmGauge.visible }
            Gauge {
                id: warmGauge
                revealIndex: 2
                visible: !!root.screen && root.screen.warmth !== null && root.screen.warmth !== undefined
                level: root.screen ? (root.screen.warmth || 0) / 100 : 0
                glyph: "\uF0DE"   // mgc moon
                showValue: false
                onMoved: (v) => LueurState.set(root.sid, "warmth", v)
            }

            Label { text: "Colour preset"; visible: presetSeg.visible }
            BaliseSegmented {
                id: presetSeg
                RevealPop { item: presetSeg; index: 3 }
                width: parent.width
                height: 36
                visible: !!root.screen && (root.screen.presets || []).length > 1
                options: root.options(root.screen ? root.screen.presets : [])
                value: root.screen && root.screen.preset ? root.screen.preset : ""
                onPicked: (v) => LueurState.set(root.sid, "preset", v)
            }

            Item { width: 1; height: 4; visible: offRow.visible }

            Rectangle {
                CutPane {
                    visible: IslandStyle.cut
                    z: -1
                    radius: parent.radius
                    fillColor: parent.cutFill
                    strokeWidth: parent.cutStroke
                    strokeColor: parent.border.color
                }
                id: offRow
                RevealPop { item: offRow; index: 4 }
                visible: !!root.screen && root.screen.canPowerOff
                width: parent.width
                height: 50
                radius: IslandStyle.round(20)
                readonly property color cutFill: offArea.containsMouse ? DrawerTheme.cardHover : DrawerTheme.card
                color: IslandStyle.cut ? "transparent" : cutFill
                readonly property real cutStroke: DrawerTheme.edgeWidth()
                border.width: IslandStyle.cut ? 0 : cutStroke
                border.color: DrawerTheme.edgeColour()
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    renderType: Text.QtRendering
                    font.hintingPreference: Font.PreferNoHinting
                    text: "Turn off screen"
                    color: DrawerTheme.primary
                    font.family: Fonts.ui
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: offArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: LueurState.set(root.sid, "power", "off")
                }
            }
        }
    }

    component Label: Text {
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        color: DrawerTheme.secondary
        font.family: Fonts.ui
        font.pixelSize: 12
        leftPadding: 4
        topPadding: 6
    }

    // The thick bar of BaliseScreenRow: the fill IS the handle, the glyph
    // in the inverse ink over it, the percentage at the right.
    component Gauge: Rectangle {
        id: gauge
        property int revealIndex: 0
        property real level: 0
        property string glyph: ""
        property bool showValue: true
        signal moved(int value)

        RevealPop { item: gauge; index: gauge.revealIndex }

        width: parent ? parent.width : 0
        height: 38
        radius: height / 2
        color: DrawerTheme.cardRaised

        function apply(x) {
            gauge.moved(Math.round(Math.max(0, Math.min(1, x / gauge.width)) * 100));
        }

        Item {
            id: gfill
            height: parent.height
            width: parent.width * Math.max(0, Math.min(1, gauge.level))
            clip: true
            Behavior on width { enabled: !gdrag.pressed; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Rectangle {
                width: gauge.width
                height: gauge.height
                radius: gauge.radius
                color: DrawerTheme.on
            }
        }

        Text {
            id: gglyph
            anchors.verticalCenter: parent.verticalCenter
            x: (parent.height - width) / 2
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
            text: gauge.glyph
            color: gfill.width >= gglyph.x + gglyph.width ? DrawerTheme.onInk : DrawerTheme.primary
            font.family: Fonts.iconMingcute
            font.pixelSize: 17
        }

        Text {
            visible: gauge.showValue
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 13
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
            text: Math.round(gauge.level * 100)
            color: gfill.width > parent.width - 44 ? DrawerTheme.onInk : DrawerTheme.primary
            font.family: Fonts.ui
            font.pixelSize: 13
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }

        MouseArea {
            id: gdrag
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: (m) => gauge.apply(m.x)
            onPositionChanged: (m) => { if (pressed) gauge.apply(m.x); }
            onWheel: (w) => gauge.moved(Math.round(Math.max(0, Math.min(1, gauge.level + (w.angleDelta.y > 0 ? 0.05 : -0.05))) * 100))
        }
    }
}
