import QtQuick
import "../../theme"
import "../../services"
import ".."   // CutPane

// Today: the session under way, the next one, a session started now, and
// what comes after. Nothing is suggested unless asked for ("c'est moi qui
// décide d'ouvrir boussole").
Column {
    id: root

    spacing: 26

    readonly property var b: ProgrammeState
    readonly property var t: b.tracking
    // Under way: the session followed, as today's list shows it.
    readonly property var active: {
        const id = root.t ? root.t.session : "";
        for (const r of root.b.today) if (r.id === id || (id === "" && r.state === "started")) return r;
        return null;
    }
    // "Start a session": the subject chosen, then the time.
    property string subject: ""
    readonly property var next: root.b.status.then || null
    // "Later" opened on the next session: until when.
    property bool choosing: false
    property bool starting: false
    onChoosingChanged: root.b.laterTyping = root.choosing
    Connections {
        target: root.b
        function onPanelOpenChanged() { if (!root.b.panelOpen) { root.choosing = false; root.starting = false; root.subject = ""; } }
    }

    function hm(m) {
        return m >= 60 ? Math.floor(m / 60) + " h" + (m % 60 ? " " + ("0" + (m % 60)).slice(-2) : "") : m + " min";
    }
    function minutes(a, z) {
        const p = (a || "0:0").split(":"), q = (z || "0:0").split(":");
        return (+q[0] * 60 + +q[1]) - (+p[0] * 60 + +p[1]);
    }
    readonly property string todayIso: Qt.formatDate(new Date(root.b.nowMs), "yyyy-MM-dd")

    component Label: ProgrammeText {
        color: DrawerTheme.secondary
        font.pixelSize: 13
        font.weight: Font.Medium
    }

    ProgrammeText {
        visible: !root.b.daemonConnected
        width: parent.width
        text: root.b.tr("Programme isn't responding. Restart it with systemctl --user restart programme.", "Programme ne répond pas. Relance-le avec systemctl --user restart programme.")
        color: DrawerTheme.secondary
    }

    // ---- nothing set up yet ------------------------------------------------
    Rectangle {
        CutPane {
            visible: IslandStyle.cut
            z: -1
            radius: parent.radius
            fillColor: parent.cutFill
            strokeWidth: parent.cutStroke
            strokeColor: parent.border.color
        }
        visible: root.b.daemonConnected && root.b.setupNeeded
        width: parent.width
        height: setupCol.implicitHeight + 36
        radius: IslandStyle.round(20)
        readonly property color cutFill: DrawerTheme.card
        color: IslandStyle.cut ? "transparent" : cutFill
        readonly property real cutStroke: DrawerTheme.edgeWidth()
        border.width: IslandStyle.cut ? 0 : cutStroke
        border.color: DrawerTheme.edgeColour()
        Column {
            id: setupCol
            x: 18
            y: 18
            width: parent.width - 36
            spacing: 12
            ProgrammeText { width: parent.width; text: root.b.tr("Set Programme up", "Régler Programme"); font.pixelSize: 17; font.weight: Font.Medium }
            ProgrammePill { primary: true; text: root.b.tr("Start", "Commencer"); onClicked: root.b.openSetup() }
        }
    }

    // ---- Later holds -----------------------------------------------------
    Rectangle {
        CutPane {
            visible: IslandStyle.cut
            z: -1
            radius: parent.radius
            fillColor: parent.cutFill
            strokeWidth: parent.cutStroke
            strokeColor: parent.border.color
        }
        visible: root.b.daemonConnected && root.b.away !== "" && !root.active
        width: parent.width
        height: 64
        radius: IslandStyle.round(20)
        readonly property color cutFill: DrawerTheme.clear(DrawerTheme.card)
        color: IslandStyle.cut ? "transparent" : cutFill
        readonly property real cutStroke: 1
        border.width: IslandStyle.cut ? 0 : cutStroke
        border.color: DrawerTheme.faint
        ProgrammeText {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 36 - backPill.width
            text: root.b.tr("Nothing ", "Rien ") + root.b.away
            font.pixelSize: 15
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        ProgrammePill {
            id: backPill
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: root.b.tr("Back now", "De retour")
            onClicked: root.b.back()
        }
    }

    // ---- under way ---------------------------------------------------------
    Column {
        visible: root.active !== null
        width: parent.width
        spacing: 10
        Label { text: root.b.tr("Under way", "En cours") }
        // Outlined like "Next", no solid fill.
        Rectangle {
            CutPane {
                visible: IslandStyle.cut
                z: -1
                radius: parent.radius
                fillColor: parent.cutFill
                strokeWidth: parent.cutStroke
                strokeColor: parent.border.color
            }
            width: parent.width
            height: activeCol.implicitHeight + 36
            radius: IslandStyle.round(20)
            readonly property color cutFill: DrawerTheme.clear(DrawerTheme.card)
            color: IslandStyle.cut ? "transparent" : cutFill
            readonly property real cutStroke: DrawerTheme.edgeWidth(1)
            border.width: IslandStyle.cut ? 0 : cutStroke
            border.color: DrawerTheme.edgeColour(DrawerTheme.faint)
            Column {
                id: activeCol
                x: 18
                y: 18
                width: parent.width - 36
                spacing: 14
                Item {
                    width: parent.width
                    height: activeTitle.implicitHeight
                    ProgrammeText {
                        id: activeTitle
                        text: root.active ? root.active.title : ""
                        font.pixelSize: 24
                        font.weight: Font.Medium
                    }
                    ProgrammeText {
                        anchors.right: parent.right
                        anchors.baseline: activeTitle.baseline
                        text: root.t ? Math.floor(root.b.effectiveSecs / 60) + root.b.tr(" min", " min") : ""
                        color: DrawerTheme.secondary
                        font.pixelSize: 14
                    }
                }
                // Only the course's window counts: said when it is not in front.
                ProgrammeText {
                    visible: root.t !== null && root.t.watched && !root.t.counting
                    width: parent.width
                    text: root.b.tr("Paused while Boussole isn't in front.", "En pause tant que Boussole n'est pas devant.")
                    color: DrawerTheme.secondary
                    font.pixelSize: 13
                }
                Row {
                    spacing: 8
                    ProgrammePill {
                        visible: root.active !== null && root.active.launch === true
                        primary: true
                        text: root.b.tr("Launch", "Lancer")
                        onClicked: root.b.launch(root.active.id)
                    }
                    ProgrammePill {
                        text: root.b.tr("Done", "Fini")
                        onClicked: root.b.done(root.active.id)
                    }
                }
            }
        }
    }

    // ---- just closed: a way back -------------------------------------------
    Rectangle {
        CutPane {
            visible: IslandStyle.cut
            z: -1
            radius: parent.radius
            fillColor: parent.cutFill
            strokeWidth: parent.cutStroke
            strokeColor: parent.border.color
        }
        visible: root.b.justClosed !== ""
        width: parent.width
        height: 56
        radius: IslandStyle.round(20)
        readonly property color cutFill: DrawerTheme.card
        color: IslandStyle.cut ? "transparent" : cutFill
        readonly property real cutStroke: DrawerTheme.edgeWidth()
        border.width: IslandStyle.cut ? 0 : cutStroke
        border.color: DrawerTheme.edgeColour()
        ProgrammeText {
            anchors.verticalCenter: parent.verticalCenter
            x: 18
            text: root.b.tr("Done", "Finie")
            font.weight: Font.Medium
        }
        ProgrammePill {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 8
            text: root.b.tr("Undo", "Annuler")
            onClicked: root.b.undoClose()
        }
    }

    // ---- next, and a session now ------------------------------------------
    Column {
        visible: root.b.daemonConnected && !root.b.setupNeeded && !root.active
        width: parent.width
        spacing: 10
        Label { visible: root.next !== null; text: root.b.tr("Next", "Ensuite") }
        Rectangle {
            CutPane {
                visible: IslandStyle.cut
                z: -1
                radius: parent.radius
                fillColor: parent.cutFill
                strokeWidth: parent.cutStroke
                strokeColor: parent.border.color
            }
            visible: root.next !== null
            width: parent.width
            height: nextCol.implicitHeight + 32
            radius: IslandStyle.round(20)
            readonly property color cutFill: DrawerTheme.clear(DrawerTheme.card)
            color: IslandStyle.cut ? "transparent" : cutFill
            readonly property real cutStroke: DrawerTheme.edgeWidth(1)
            border.width: IslandStyle.cut ? 0 : cutStroke
            border.color: DrawerTheme.edgeColour(DrawerTheme.faint)
            Column {
                id: nextCol
                x: 18
                y: 16
                width: parent.width - 36
                spacing: 16
                Item {
                    width: parent.width
                    height: Math.max(nextText.implicitHeight, nextPills.height)
                    Column {
                        id: nextText
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        ProgrammeText {
                            text: root.next ? root.next.title : ""
                            font.pixelSize: 17
                            font.weight: Font.Medium
                        }
                        ProgrammeText {
                            text: root.next ? (root.next.date !== root.todayIso ? Qt.formatDate(new Date(root.next.date + "T12:00"), "ddd ") : "")
                                              + root.next.start + " · " + root.hm(root.minutes(root.next.start, root.next.end)) : ""
                            color: DrawerTheme.secondary
                            font.pixelSize: 13
                        }
                    }
                    Row {
                        id: nextPills
                        visible: !root.choosing
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        ProgrammePill { text: root.b.tr("Later", "Plus tard"); onClicked: root.choosing = true }
                        ProgrammePill { text: root.b.tr("Start", "Commencer"); onClicked: root.b.start(root.next.id) }
                    }
                }

                // Later, until: the nearest choices, or a time or a day typed.
                Column {
                    visible: root.choosing
                    width: parent.width
                    spacing: 8
                    Label { text: root.b.tr("Later, until", "Plus tard, jusqu'à") }
                    Grid {
                        id: choices
                        width: parent.width
                        columns: 2
                        spacing: 8
                        Repeater {
                            model: root.b.laterChoices
                            delegate: Rectangle {
                                id: choice
                                required property var modelData
                                width: (choices.width - choices.spacing) / 2
                                height: 44
                                radius: IslandStyle.round(14)
                                color: choiceHit.containsMouse ? DrawerTheme.cardHover : DrawerTheme.clear(DrawerTheme.cardHover)
                                Behavior on color { ColorAnimation { duration: 120 } }
                                border.width: 1
                                border.color: DrawerTheme.faint
                                ProgrammeText {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: choice.modelData.label
                                    font.pixelSize: 14
                                }
                                ProgrammeText {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String(choice.modelData.until).replace(/^(until|jusqu'à) /, "")
                                    color: DrawerTheme.muted
                                    font.pixelSize: 12
                                }
                                MouseArea {
                                    id: choiceHit
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.b.later(choice.modelData.id);
                                        root.choosing = false;
                                    }
                                }
                            }
                        }
                    }
                    ProgrammeField {
                        id: typed
                        width: parent.width
                        placeholder: root.b.tr("A time or a day: 21:30, sun", "Une heure ou un jour : 21:30, dim")
                        onAccepted: {
                            if (typed.text.trim() === "") return;
                            root.b.later(typed.text.trim());
                            typed.text = "";
                            root.choosing = false;
                        }
                    }
                    ProgrammePill {
                        text: root.b.tr("Cancel", "Annuler")
                        onClicked: root.choosing = false
                    }
                }
            }
        }

        // A session now, on what you choose: the most useful work first.
        Rectangle {
            CutPane {
                visible: IslandStyle.cut
                z: -1
                radius: parent.radius
                fillColor: parent.cutFill
                strokeWidth: parent.cutStroke
                strokeColor: parent.border.color
            }
            width: parent.width
            height: 52
            radius: IslandStyle.round(20)
            readonly property color cutFill: startHit.containsMouse ? DrawerTheme.cardHover : DrawerTheme.clear(DrawerTheme.cardHover)
            color: IslandStyle.cut ? "transparent" : cutFill
            Behavior on color { ColorAnimation { duration: 120 } }
            readonly property real cutStroke: DrawerTheme.edgeWidth(1)
            border.width: IslandStyle.cut ? 0 : cutStroke
            border.color: DrawerTheme.edgeColour(DrawerTheme.faint)
            ProgrammeText {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                text: (root.starting ? "− " : "+ ") + root.b.tr("Start a session", "Lancer une séance")
                font.pixelSize: 15
                font.weight: Font.Medium
            }
            MouseArea {
                id: startHit
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.starting = !root.starting
            }
        }
        // The subject, then the time: started at once, its command run.
        Column {
            visible: root.starting
            width: parent.width
            spacing: 8
            Label { text: root.subject === "" ? root.b.tr("Which subject", "Quel module") : root.subject + root.b.tr(" · for how long", " · combien de temps") }
            Flow {
                width: parent.width
                spacing: 8
                Repeater {
                    model: root.subject === "" ? (root.b.status.subjects || []) : [30, 45, 60, 90]
                    delegate: ProgrammePill {
                        required property var modelData
                        text: root.subject === "" ? modelData : root.hm(modelData)
                        onClicked: {
                            if (root.subject === "") {
                                root.subject = modelData;
                                return;
                            }
                            root.b.free(root.subject, modelData);
                            root.subject = "";
                            root.starting = false;
                        }
                    }
                }
            }
        }
    }

    // ---- the timetable at a glance: today's courses left, else the next day's
    Column {
        readonly property var c: root.b.status.courses || null
        visible: c !== null && c.rows.length > 0 && !root.starting
        width: parent.width
        spacing: 2
        Label { text: parent.c ? root.b.tr("Courses · ", "Cours · ") + parent.c.label : ""; bottomPadding: 6 }
        Repeater {
            model: parent.c ? parent.c.rows : []
            delegate: Item {
                required property var modelData
                width: root.width
                height: 36
                // A dot in the margin before the course under way.
                Rectangle {
                    visible: modelData.now
                    x: -12
                    anchors.verticalCenter: courseTime.verticalCenter
                    width: 6
                    height: 6
                    radius: 3
                    color: DrawerTheme.primary
                }
                ProgrammeText {
                    id: courseTime
                    anchors.verticalCenter: parent.verticalCenter
                    width: 92
                    text: modelData.start + "–" + modelData.end
                    color: modelData.now ? DrawerTheme.primary : DrawerTheme.secondary
                    font.pixelSize: 13
                    font.features: { "tnum": 1 }
                }
                ProgrammeText {
                    anchors.left: courseTime.right
                    anchors.leftMargin: 14
                    anchors.right: courseRoom.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.title
                    font.pixelSize: 15
                    font.weight: modelData.now ? Font.Medium : Font.Normal
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
                ProgrammeText {
                    id: courseRoom
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.room
                    color: DrawerTheme.muted
                    font.pixelSize: 13
                }
            }
        }
    }

    // ---- coming up -----------------------------------------------------------
    Column {
        visible: (root.b.status.upcoming || []).length > 0 && !root.starting
        width: parent.width
        spacing: 2
        Label { text: root.b.tr("Coming up", "À venir"); bottomPadding: 6 }
        Repeater {
            model: root.b.status.upcoming || []
            // Grouped by day: the day once, over its first row, rather
            // than on every row ("day" is empty for today).
            delegate: Column {
                id: upRow
                required property var modelData
                required property int index
                readonly property string day: modelData.day !== undefined ? modelData.day : ""
                readonly property bool opensDay: upRow.day !== ""
                    && (upRow.index === 0 || (root.b.status.upcoming[upRow.index - 1] || {}).day !== upRow.day)
                width: root.width

                ProgrammeText {
                    visible: upRow.opensDay
                    topPadding: upRow.index === 0 ? 0 : 10
                    bottomPadding: 2
                    text: upRow.day
                    color: DrawerTheme.muted
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }
            Row {
                width: root.width
                height: 36
                spacing: 14
                ProgrammeText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 92
                    text: modelData.time !== undefined ? modelData.time : modelData.when
                    color: DrawerTheme.secondary
                    font.pixelSize: 13
                    font.features: { "tnum": 1 }
                }
                ProgrammeText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 92 - 70 - 28
                    text: modelData.title
                    font.pixelSize: 15
                    elide: Text.ElideRight
                }
                ProgrammeText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 70
                    horizontalAlignment: Text.AlignRight
                    text: modelData.len
                    color: DrawerTheme.muted
                    font.pixelSize: 13
                }
            }
            }
        }
    }

    ProgrammeText {
        visible: root.b.daemonConnected && !root.b.setupNeeded && root.next === null && !root.active
        width: parent.width
        text: root.b.paused ? root.b.tr("Paused.", "En pause.") : root.b.tr("Nothing planned.", "Rien de prévu.")
        color: DrawerTheme.secondary
    }
}
