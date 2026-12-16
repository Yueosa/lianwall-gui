import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".." as App

Button {
    id: control
    property string iconName: ""
    property bool iconFilled: false
    property string kind: "outline"   // primary | tonal | outline | flat | danger
    property string hint: ""
    property bool selected: false
    property int iconSize: 16

    implicitHeight: 34
    implicitWidth: contentItem.implicitWidth + (text.length ? 24 : 18)
    padding: 8
    hoverEnabled: true
    opacity: enabled ? 1 : 0.45

    readonly property color ink: kind === "primary"
        ? App.Theme.textOnAccent
        : kind === "danger"
            ? App.Theme.error
            : (selected || kind === "tonal")
                ? App.Theme.accent
                : App.Theme.text

    background: Rectangle {
        radius: control.text.length ? 10 : height / 2
        color: control.kind === "primary"
            ? (control.down ? App.Theme.accentPressed : control.hovered ? App.Theme.accentHover : App.Theme.accent)
            : control.kind === "danger"
                ? (control.hovered ? App.Theme.errorContainer : "transparent")
                : (control.kind === "tonal" || control.selected)
                    ? App.Theme.accentContainer
                    : control.hovered
                        ? App.Theme.cardHover
                        : "transparent"
        border.color: control.activeFocus
            ? App.Theme.accent
            : control.kind === "danger"
                ? App.Theme.error
                : control.kind === "outline"
                    ? (control.hovered ? App.Theme.borderStrong : App.Theme.border)
                    : "transparent"
        border.width: 1

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }
    }

    contentItem: RowLayout {
        spacing: control.text.length && control.iconName.length ? 7 : 0
        UiIcon {
            visible: control.iconName.length > 0
            name: control.iconName
            filled: control.iconFilled
            color: control.ink
            Layout.preferredWidth: control.iconSize
            Layout.preferredHeight: control.iconSize
        }
        Text {
            textFormat: Text.PlainText
            visible: control.text.length > 0
            text: control.text
            color: control.ink
            font.pixelSize: 12
            font.weight: control.kind === "primary" || control.selected ? Font.Medium : Font.Normal
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
        }
    }

    UiToolTip {
        visible: control.hovered && control.hint.length > 0
        text: control.hint
    }
}
