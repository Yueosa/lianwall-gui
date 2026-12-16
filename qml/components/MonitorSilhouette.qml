import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".." as App

/// 物理显示器轮廓卡片：按真实逻辑比例渲染壁纸实时预览、主屏徽标、状态与快捷切换
Item {
    id: root

    property string outputName: ""
    property string outputDescription: ""
    property int outputWidth: 1920
    property int outputHeight: 1080
    property int outputPhysicalWidth: 1920
    property int outputPhysicalHeight: 1080
    property real outputRefreshHz: 0
    property string outputOrientation: "landscape"
    property bool outputIsPrimary: false
    property string outputMode: "Video"
    property string outputCurrentPath: ""
    property string outputCurrentTitle: ""
    property string outputPhase: "idle"
    property bool outputPaused: false
    property int outputNextSwitchSecs: -1
    property bool outputVramDegraded: false
    property string outputLastError: ""
    property bool outputBusy: false
    property string outputEffectiveFit: "crop"
    property bool selected: false
    property int thumbnailToken: 0

    signal selectedClicked()
    signal doubleClicked()
    signal prevRequested()
    signal nextRequested()

    readonly property bool hovered: cardMouse.containsMouse || prevBtn.hovered || nextBtn.hovered
    readonly property int standHeight: 12

    function formatCountdown(secs) {
        if (secs < 0)
            return ""
        const h = Math.floor(secs / 3600)
        const m = Math.floor((secs % 3600) / 60)
        const s = secs % 60
        const mm = String(m).padStart(2, "0")
        const ss = String(s).padStart(2, "0")
        return h > 0 ? (h + ":" + mm + ":" + ss) : (mm + ":" + ss)
    }

    function imageFillMode() {
        if (outputEffectiveFit === "fit")
            return Image.PreserveAspectFit
        if (outputEffectiveFit === "stretch")
            return Image.Stretch
        return Image.PreserveAspectCrop
    }

    scale: selected ? 1.014 : (hovered ? 1.007 : 1.0)
    Behavior on scale {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    // 焦点外光晕
    Rectangle {
        visible: root.selected
        anchors.fill: bezelFrame
        anchors.margins: -5
        radius: 17
        color: "transparent"
        border.color: App.Theme.accent
        border.width: 2
        opacity: 0.34
    }

    // 物理显示器外壳
    Rectangle {
        id: bezelFrame
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.standHeight
        radius: 13
        color: App.Theme.bezel
        border.width: root.selected ? 2.5 : 1.2
        border.color: root.selected
            ? App.Theme.accent
            : root.hovered
                ? App.Theme.borderStrong
                : App.Theme.bezelBorder

        Behavior on border.color { ColorAnimation { duration: 150 } }

        // 屏幕视口
        Rectangle {
            id: screenViewport
            anchors.fill: parent
            anchors.margins: 5
            radius: 8
            color: "#121018"
            clip: true

            // 壁纸缩略图预览
            Image {
                id: previewImage
                anchors.fill: parent
                asynchronous: true
                cache: true
                smooth: true
                mipmap: true
                fillMode: root.imageFillMode()
                sourceSize.width: Math.max(320, Math.round(screenViewport.width * 1.5))
                sourceSize.height: Math.max(320, Math.round(screenViewport.height * 1.5))
                source: root.outputCurrentPath.length > 0
                    ? ("image://thumbnail/" + encodeURIComponent(root.outputCurrentPath) + "?t=" + root.thumbnailToken)
                    : ""
                opacity: status === Image.Ready ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 220 } }
            }

            // 空闲/无壁纸占位态
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 6
                visible: root.outputCurrentPath.length === 0 || previewImage.status === Image.Error
                UiIcon {
                    name: root.outputOrientation === "portrait" ? "portrait" : "monitor"
                    color: "#77FFFFFF"
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                }
                Text {
                    text: root.outputCurrentPath.length === 0 ? qsTr("等待壁纸") : qsTr("预览不可用")
                    textFormat: Text.PlainText
                    color: "#99FFFFFF"
                    font.pixelSize: 11
                    Layout.alignment: Qt.AlignHCenter
                }
            }

            // 顶部微渐变保障浮标可读性
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Math.min(54, parent.height * 0.35)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#780A0910" }
                    GradientStop { position: 1.0; color: "#000A0910" }
                }
            }

            // 底部柔和遮罩（标题 + 倒计时）
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Math.min(62, parent.height * 0.42)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#000A0910" }
                    GradientStop { position: 0.55; color: "#8C0A0910" }
                    GradientStop { position: 1.0; color: "#CF0A0910" }
                }
            }

            // 左上角：屏幕名 + 主屏星标
            Rectangle {
                id: namePill
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: 8
                height: 24
                width: Math.min(parent.width - 72, nameRow.implicitWidth + 16)
                radius: 12
                color: App.Theme.glassBg
                border.color: root.selected ? App.Theme.accent : App.Theme.glassBorder
                border.width: 1

                RowLayout {
                    id: nameRow
                    anchors.centerIn: parent
                    spacing: 5
                    UiIcon {
                        visible: root.outputIsPrimary
                        name: "star"
                        filled: true
                        color: App.Theme.accent
                        Layout.preferredWidth: 11
                        Layout.preferredHeight: 11
                    }
                    Text {
                        text: root.outputName
                        textFormat: Text.PlainText
                        color: "#FFFFFF"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: screenViewport.width >= 210
                        text: root.outputWidth + "×" + root.outputHeight
                        textFormat: Text.PlainText
                        color: "#B3FFFFFF"
                        font.pixelSize: 10
                    }
                }
            }

            // 右上角：模式 / VRAM 降级 / 异常徽标
            RowLayout {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 5

                Rectangle {
                    visible: root.outputVramDegraded
                    height: 22
                    implicitWidth: vramRow.implicitWidth + 12
                    radius: 11
                    color: "#D9523912"
                    border.color: App.Theme.warning
                    border.width: 1
                    RowLayout {
                        id: vramRow
                        anchors.centerIn: parent
                        spacing: 4
                        UiIcon {
                            name: "warning"
                            color: App.Theme.warning
                            Layout.preferredWidth: 11
                            Layout.preferredHeight: 11
                        }
                        Text {
                            visible: screenViewport.width >= 150
                            text: qsTr("VRAM")
                            textFormat: Text.PlainText
                            color: "#FFE7B3"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }
                }

                Rectangle {
                    visible: root.outputLastError.length > 0
                    height: 22
                    implicitWidth: 22
                    radius: 11
                    color: "#D95B1C28"
                    border.color: App.Theme.error
                    border.width: 1
                    UiIcon {
                        anchors.centerIn: parent
                        name: "warning"
                        color: App.Theme.error
                        width: 12
                        height: 12
                    }
                }

                Rectangle {
                    height: 22
                    implicitWidth: modeRow.implicitWidth + 12
                    radius: 11
                    color: App.Theme.glassBg
                    border.color: App.Theme.glassBorder
                    border.width: 1
                    RowLayout {
                        id: modeRow
                        anchors.centerIn: parent
                        spacing: 4
                        UiIcon {
                            name: root.outputMode === "Image" ? "image" : "video"
                            color: "#E6FFFFFF"
                            Layout.preferredWidth: 11
                            Layout.preferredHeight: 11
                        }
                        Text {
                            visible: screenViewport.width >= 175
                            text: root.outputMode === "Image" ? qsTr("图片") : qsTr("视频")
                            textFormat: Text.PlainText
                            color: "#E6FFFFFF"
                            font.pixelSize: 10
                        }
                    }
                }
            }

            // 底部：壁纸标题 + 倒计时/状态
            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.bottomMargin: 8
                spacing: 8

                Text {
                    text: root.outputCurrentTitle.length > 0 ? root.outputCurrentTitle : qsTr("未设置壁纸")
                    textFormat: Text.PlainText
                    color: "#F2FFFFFF"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                RowLayout {
                    spacing: 4
                    visible: root.outputPaused || root.outputNextSwitchSecs >= 0
                    UiIcon {
                        name: root.outputPaused ? "pause" : "clock"
                        color: root.outputPaused ? App.Theme.warning : "#CCFFFFFF"
                        Layout.preferredWidth: 11
                        Layout.preferredHeight: 11
                    }
                    Text {
                        text: root.outputPaused
                            ? qsTr("已暂停")
                            : root.formatCountdown(root.outputNextSwitchSecs)
                        textFormat: Text.PlainText
                        color: root.outputPaused ? App.Theme.warning : "#CCFFFFFF"
                        font.pixelSize: 10
                        font.family: "monospace"
                    }
                }
            }

            // 点击与悬停热区（置于悬浮按钮下方）
            MouseArea {
                id: cardMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.selectedClicked()
                onDoubleClicked: root.doubleClicked()
            }

            // 悬停快捷切换微按钮
            Button {
                id: prevBtn
                visible: screenViewport.width >= 150 && !root.outputBusy
                opacity: root.hovered ? 1.0 : 0.0
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                hoverEnabled: true
                background: Rectangle {
                    radius: 14
                    color: prevBtn.hovered ? "#E616141F" : App.Theme.glassBg
                    border.color: App.Theme.glassBorder
                }
                contentItem: UiIcon {
                    name: "prev"
                    color: "#FFFFFF"
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                }
                onClicked: {
                    root.selectedClicked()
                    root.prevRequested()
                }
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }

            Button {
                id: nextBtn
                visible: screenViewport.width >= 150 && !root.outputBusy
                opacity: root.hovered ? 1.0 : 0.0
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                hoverEnabled: true
                background: Rectangle {
                    radius: 14
                    color: nextBtn.hovered ? "#E616141F" : App.Theme.glassBg
                    border.color: App.Theme.glassBorder
                }
                contentItem: UiIcon {
                    name: "next"
                    color: "#FFFFFF"
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                }
                onClicked: {
                    root.selectedClicked()
                    root.nextRequested()
                }
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }

            // 单屏切换中微遮罩（不阻塞其他屏幕）
            Rectangle {
                anchors.fill: parent
                visible: root.outputBusy || root.outputPhase === "preparing"
                color: "#88100E16"

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8
                    BusyIndicator {
                        running: parent.parent.visible
                        implicitWidth: 20
                        implicitHeight: 20
                    }
                    Text {
                        text: qsTr("切换中…")
                        textFormat: Text.PlainText
                        color: "#F2FFFFFF"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
            }

            // 内圈圆角遮角修饰框，保证软件渲染下内框依然柔和
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: "transparent"
                border.color: App.Theme.bezel
                border.width: 1
            }
        }
    }

    // 极简显示器底座轮廓
    Item {
        anchors.horizontalCenter: bezelFrame.horizontalCenter
        anchors.top: bezelFrame.bottom
        width: Math.min(76, Math.max(36, bezelFrame.width * 0.28))
        height: root.standHeight

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: Math.max(12, parent.width * 0.24)
            height: 7
            color: App.Theme.bezelBorder
            opacity: 0.72
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            width: parent.width
            height: 4
            radius: 2
            color: root.selected ? App.Theme.accent : App.Theme.bezelBorder
            opacity: root.selected ? 0.85 : 0.65
            Behavior on color { ColorAnimation { duration: 150 } }
        }
    }
}
