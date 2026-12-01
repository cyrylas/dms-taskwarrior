import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Widgets
import qs.Modules.Plugins
import qs.DCommon.Widgets
import "translations.js" as Tr

PluginComponent {
    id: root
    layerNamespacePlugin: "taskwarrior"

    property var tasks: []
    readonly property int pendingCount: tasks.length
    property bool showAddInput: false
    readonly property string lang: Qt.locale().name.split(/[_-]/)[0]
    function tr(key) { return Tr.tr(key, lang) }
    function trn(key, count) { return Tr.trn(key, count, lang) }

    function formatDue(raw) {
        if (!raw) return ""
        const due = new Date(
            raw.substring(0,4) + "-" + raw.substring(4,6) + "-" + raw.substring(6,8) +
            "T" + raw.substring(9,11) + ":" + raw.substring(11,13) + ":" + raw.substring(13,15) + "Z"
        )
        const diffMin = Math.round((due - new Date()) / 60000)
        if (diffMin < -2880) return Math.round(diffMin / 1440) + "d"
        if (diffMin < -1440) return tr("yesterday")
        if (diffMin < -60)   return Math.round(diffMin / 60) + "h"
        if (diffMin < 0)     return diffMin + "min"
        if (diffMin < 1)     return tr("now")
        if (diffMin < 60)    return diffMin + "min"
        if (diffMin < 1440)  return Math.round(diffMin / 60) + "h"
        if (diffMin < 2880)  return tr("tomorrow")
        return Math.round(diffMin / 1440) + "d"
    }

    function markDone(uuid) {
        const p = doneProcessComponent.createObject(root, { taskUuid: uuid })
        if (p) p.running = true
    }

    function addTask(args) {
        if (args.trim().length === 0) return
        const p = addTaskProcessComponent.createObject(root, { args: args })
        if (p) p.running = true
    }

    function submitTask(inputField) {
        root.addTask(inputField.text)
        inputField.text = ""
        root.showAddInput = false
    }

    Component {
        id: doneProcessComponent

        Process {
            property string taskUuid: ""
            command: ["task", taskUuid.toString(), "done"]

            onExited: (exitCode) => {
                if (exitCode !== 0)
                    console.error("[taskwarrior] failed to complete task", taskUuid)
                taskProcess.running = true
                destroy()
            }
        }
    }

    Component {
        id: addTaskProcessComponent
        Process {
            property string args: ""
            command: ["task", "add"].concat(args.trim().split(/\s+/).filter(s => s.length > 0))
            onExited: (exitCode) => {
                if (exitCode !== 0)
                    console.error("[taskwarrior] failed to add task")
                taskProcess.running = true
                destroy()
            }
        }
    }

    Process {
        id: taskProcess
        running: false
        command: ["sh", "-c", "task status:pending export"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text)
                    root.tasks = parsed.sort((a, b) => (b.urgency ?? 0) - (a.urgency ?? 0))
                } catch (e) {
                    console.error("[taskwarrior] parse error:", e)
                }
            }
        }
    }

    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: taskProcess.running = true
    }

    Component.onCompleted: taskProcess.running = true

    horizontalBarPill: Component {
        Row {
            spacing: (root.barConfig?.noBackground ?? false) ? 1 : 2

            DIcon {
                name: "task_alt"
                size: Theme.barIconSize(root.barThickness, -4)
                color: Theme.widgetIconColor
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                text: root.pendingCount.toString()
                font.pixelSize: Theme.barTextSize(root.barThickness, root.barConfig?.fontScale)
                color: Theme.widgetTextColor
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: 1

            DIcon {
                name: "task_alt"
                size: Theme.barIconSize(root.barThickness)
                color: Theme.widgetIconColor
                anchors.horizontalCenter: parent.horizontalCenter
            }

            StyledText {
                text: root.pendingCount.toString()
                font.pixelSize: Theme.barTextSize(root.barThickness, root.barConfig?.fontScale)
                color: Theme.widgetTextColor
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    popoutContent: Component {
        PopoutComponent {
            headerText: tr("Tasks")
            detailsText: trn("%{count} pending", root.pendingCount)
            showCloseButton: true

            headerActions: Component {
                Row {
                    spacing: 4
                    DActionButton {
                        iconName: "add"
                        iconColor: Theme.surfaceVariantText
                        buttonSize: 28
                        tooltipText: tr("Add task")
                        tooltipSide: "bottom"
                        onClicked: {
                            root.showAddInput = !root.showAddInput
                            if (!root.showAddInput) addInput.text = ""
                        }
                    }
                    DActionButton {
                        iconName: "refresh"
                        iconColor: Theme.surfaceVariantText
                        buttonSize: 28
                        tooltipText: tr("Refresh")
                        tooltipSide: "bottom"
                        onClicked: taskProcess.running = true
                    }
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spacingS

                Row {
                    visible: root.showAddInput
                    width: parent.width
                    spacing: 4

                    DTextField {
                        id: addInput
                        placeholderText: tr("e.g. Buy milk +shopping priority:H")
                        width: parent.width - submitBtn.width - parent.spacing
                        Keys.onReturnPressed: root.submitTask(addInput)
                        Keys.onEscapePressed: {
                            root.showAddInput = false
                            addInput.text = ""
                        }
                    }

                    DButton {
                        id: submitBtn
                        text: tr("Add")
                        onClicked: root.submitTask(addInput)
                    }
                }

                Repeater {
                    model: root.tasks.slice(0, 10)

                    delegate: StyledRect {
                        required property var modelData
                        width: parent.width
                        height: cardContent.implicitHeight + Theme.spacingM * 2
                        radius: Theme.cornerRadius
                        color: Theme.withAlpha(Theme.surfaceContainerHighest, Theme.popupTransparency)

                        Row {
                            id: cardContent
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Theme.spacingM
                            spacing: Theme.spacingM

                            Rectangle {
                                width: 8; height: 8; radius: 4
                                anchors.verticalCenter: parent.verticalCenter
                                color: {
                                    const u = modelData.urgency ?? 0
                                    if (u >= 10) return Theme.error
                                    if (u >= 5)  return Theme.warning ?? Theme.primary
                                    return Theme.primary
                                }
                            }

                            Column {
                                width: parent.width - 8 - 28 - Theme.spacingM * 2
                                spacing: 2

                                StyledText {
                                    width: parent.width
                                    text: modelData.description ?? ""
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.surfaceText
                                    elide: Text.ElideRight
                                }

                                Row {
                                    spacing: Theme.spacingS
                                    visible: !!(modelData.priority || modelData.due || (modelData.tags ?? []).length > 0)

                                    Rectangle {
                                        visible: !!modelData.priority
                                        width: priorityLabel.implicitWidth + 6
                                        height: priorityLabel.implicitHeight + 2
                                        radius: 3
                                        color: {
                                            switch (modelData.priority) {
                                                case "H": return Theme.error
                                                case "M": return Theme.warning ?? Theme.primary
                                                default:  return Theme.surfaceVariantText
                                            }
                                        }
                                        anchors.verticalCenter: parent.verticalCenter

                                        StyledText {
                                            id: priorityLabel
                                            anchors.centerIn: parent
                                            text: modelData.priority ?? ""
                                            font.pixelSize: Theme.fontSizeSmall - 2
                                            color: Theme.onPrimary ?? "white"
                                            font.weight: Font.Bold
                                        }
                                    }

                                    StyledText {
                                        visible: !!modelData.due
                                        text: root.formatDue(modelData.due ?? "")
                                        font.pixelSize: Theme.fontSizeSmall - 2
                                        color: {
                                            const d = modelData.due ?? ""
                                            if (!d) return Theme.surfaceVariantText
                                            const due = new Date(d.substring(0,4)+"-"+d.substring(4,6)+"-"+d.substring(6,8)+"T"+d.substring(9,11)+":"+d.substring(11,13)+":"+d.substring(13,15)+"Z")
                                            return due < new Date() ? Theme.error : Theme.surfaceVariantText
                                        }
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Repeater {
                                        model: modelData.tags ?? []
                                        delegate: Rectangle {
                                            required property string modelData
                                            height: tagLabel.implicitHeight + 4
                                            width: tagLabel.implicitWidth + 10
                                            radius: height / 2
                                            color: Theme.surfaceContainerHigh ?? Theme.surfaceVariant ?? "#33ffffff"
                                            anchors.verticalCenter: parent.verticalCenter

                                            StyledText {
                                                id: tagLabel
                                                anchors.centerIn: parent
                                                text: modelData
                                                font.pixelSize: Theme.fontSizeSmall - 2
                                                color: Theme.primary
                                            }
                                        }
                                    }
                                }
                            }
                            DActionButton {
                                iconName: "check_circle"
                                iconColor: Theme.primary
                                buttonSize: 28
                                tooltipText: tr("Mark done")
                                tooltipSide: "left"
                                anchors.verticalCenter: parent.verticalCenter
                                onClicked: root.markDone(modelData.uuid)
                            }
                        }
                    }
                }
            }
        }
    }
}
