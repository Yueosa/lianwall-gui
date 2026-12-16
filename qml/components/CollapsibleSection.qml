import QtQuick
import QtQuick.Layouts
import ".." as App

/// 渐进式披露折叠区块：用于设置页中的高级/低频选项
Rectangle {
    id: root
    default property alias body: contentHost.data
    property string title: ""
    property string subtitle: ""
    property bool expanded: false

    color: App.Theme.surface
    radius: App.Theme.radiusLarge
    border.color: App.Theme.borderSubtle
    border.width: 1
    clip: true
    implicitHeight: headerRow.height + (expanded ? contentHost.implicitHeight + 16 : 0)

    Behavior on implicitHeight {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Column {
        anchors.left: parent.left
        anchors.right: parent.right

        Item {
            id: headerRow
            width: parent.width
            height: 52

            Rectangle {
                anchors.fill: parent
                color: headerMouse.containsMouse ? App.Theme.cardHover : "transparent"
                radius: App.Theme.radiusLarge
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 16
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: root.title
                        textFormat: Text.PlainText
                        color: App.Theme.text
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: text.length > 0
                        text: root.subtitle
                        textFormat: Text.PlainText
                        color: App.Theme.textSecondary
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                UiIcon {
                    name: "chevron"
                    color: App.Theme.textSecondary
                    width: 14
                    height: 14
                    rotation: root.expanded ? 90 : 0
                    Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }
            }

            MouseArea {
                id: headerMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.expanded = !root.expanded
            }
        }

        Rectangle {
            visible: root.expanded
            width: parent.width - 36
            anchors.horizontalCenter: parent.horizontalCenter
            height: 1
            color: App.Theme.borderSubtle
        }

        ColumnLayout {
            id: contentHost
            visible: root.expanded
            width: parent.width - 36
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
        }
    }
}
