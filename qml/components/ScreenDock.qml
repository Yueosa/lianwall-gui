import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".." as App

/// 焦点屏幕悬浮控制栏：精准控制当前选中屏幕的切图、模式、轮换间隔、拟合与解码策略
Rectangle {
    id: dock

    property var item: OutputStage.selectedItem
    property bool multiOutputCapable: OutputStage.multiOutputCapable
    property int thumbnailToken: WallpaperModel.refreshToken

    signal openGalleryForOutput(string outputName)
    signal openDiagnosticsRequested()

    readonly property string outputName: String(item.name || "")
    readonly property bool hasOutput: outputName.length > 0
    readonly property bool isPrimary: Boolean(item.isPrimary)
    readonly property string mode: String(item.mode || "Video")
    readonly property bool paused: Boolean(item.paused) || (Number(item.rotationInterval) || 0) <= 0
    readonly property int intervalSecs: Number(item.rotationInterval) || 0
    readonly property int nextSecs: item.nextSwitchSecs !== undefined ? Number(item.nextSwitchSecs) : -1
    readonly property bool busy: Boolean(item.busy)
    readonly property bool vramDegraded: Boolean(item.vramDegraded)
    readonly property string currentPath: String(item.currentPath || "")
    readonly property string currentTitle: String(item.currentTitle || "")
    readonly property string fitOverride: String(item.fitOverride || "")
    readonly property string decodeOverride: String(item.decodeOverride || "")
    readonly property string modeOverride: String(item.modeOverride || "")

    color: App.Theme.surfaceElevated
    radius: App.Theme.radiusLarge
    border.color: App.Theme.border
    border.width: 1
    implicitHeight: dockLayout.implicitHeight + 24

    function formatIntervalLabel(secs) {
        if (secs <= 0)
            return qsTr("手动")
        if (secs < 60)
            return qsTr("%1 秒").arg(secs)
        if (secs % 3600 === 0)
            return qsTr("%1 小时").arg(secs / 3600)
        if (secs % 60 === 0)
            return qsTr("%1 分钟").arg(secs / 60)
        return qsTr("%1 分 %2 秒").arg(Math.floor(secs / 60)).arg(secs % 60)
    }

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

    function resolutionText() {
        const w = Number(item.width) || 0
        const h = Number(item.height) || 0
        const hz = Number(item.refreshHz) || 0
        if (w <= 0 || h <= 0)
            return ""
        const orient = String(item.orientation || "") === "portrait" ? qsTr("竖屏") : qsTr("横屏")
        const hzPart = hz > 0 ? (" · " + Math.round(hz) + "Hz") : ""
        return w + "×" + h + hzPart + " · " + orient
    }

    function statusSubtitle() {
        if (vramDegraded)
            return qsTr("显存降级保护中")
        if (paused)
            return qsTr("自动轮换已暂停")
        if (nextSecs >= 0)
            return qsTr("下次自动切换 %1").arg(formatCountdown(nextSecs))
        return qsTr("手动切换模式")
    }

    RowLayout {
        id: dockLayout
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 14

        // 左区：当前焦点屏幕与正在播放的壁纸
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 200
            spacing: 12

            Rectangle {
                Layout.preferredWidth: String(dock.item.orientation || "") === "portrait" ? 36 : 54
                Layout.preferredHeight: String(dock.item.orientation || "") === "portrait" ? 48 : 36
                radius: 7
                color: App.Theme.input
                border.color: App.Theme.border
                clip: true

                Image {
                    anchors.fill: parent
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 120
                    sourceSize.height: 120
                    source: dock.currentPath.length > 0
                        ? ("image://thumbnail/" + encodeURIComponent(dock.currentPath) + "?t=" + dock.thumbnailToken)
                        : ""
                }
                UiIcon {
                    visible: dock.currentPath.length === 0
                    anchors.centerIn: parent
                    name: String(dock.item.orientation || "") === "portrait" ? "portrait" : "monitor"
                    color: App.Theme.textSecondary
                    width: 16
                    height: 16
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: dock.hasOutput ? dock.outputName : qsTr("未选择屏幕")
                        textFormat: Text.PlainText
                        color: App.Theme.text
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                    Rectangle {
                        visible: dock.isPrimary && dock.multiOutputCapable
                        height: 18
                        implicitWidth: primaryLabelRow.implicitWidth + 10
                        radius: 9
                        color: App.Theme.accentContainer
                        RowLayout {
                            id: primaryLabelRow
                            anchors.centerIn: parent
                            spacing: 3
                            UiIcon { name: "star"; filled: true; color: App.Theme.accent; Layout.preferredWidth: 10; Layout.preferredHeight: 10 }
                            Text {
                                text: qsTr("主屏")
                                textFormat: Text.PlainText
                                color: App.Theme.accent
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }
                    }
                    Text {
                        visible: dock.resolutionText().length > 0
                        text: dock.resolutionText()
                        textFormat: Text.PlainText
                        color: App.Theme.textSecondary
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: dock.currentTitle.length > 0 ? dock.currentTitle : qsTr("尚未分配壁纸")
                        textFormat: Text.PlainText
                        color: App.Theme.text
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        Layout.maximumWidth: 230
                    }
                    Text {
                        text: "·"
                        color: App.Theme.textDisabled
                        font.pixelSize: 11
                    }
                    Text {
                        text: dock.statusSubtitle()
                        textFormat: Text.PlainText
                        color: dock.vramDegraded ? App.Theme.warning : App.Theme.textSecondary
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
        }

        // 中区：播放控制 + 视频/图片切换
        RowLayout {
            spacing: 6

            UiButton {
                iconName: "prev"
                kind: "outline"
                implicitWidth: 34
                implicitHeight: 34
                enabled: DaemonState.daemonConnected && dock.hasOutput && !dock.busy
                hint: qsTr("上一张壁纸")
                onClicked: OutputStage.prevOutput(dock.outputName)
            }

            UiButton {
                iconName: dock.paused ? "play" : "pause"
                kind: dock.paused ? "tonal" : "outline"
                implicitWidth: 34
                implicitHeight: 34
                enabled: DaemonState.daemonConnected && dock.hasOutput
                hint: dock.paused ? qsTr("恢复自动轮换") : qsTr("暂停自动轮换")
                onClicked: OutputStage.toggleOutputPause(dock.outputName)
            }

            UiButton {
                iconName: "next"
                kind: "outline"
                implicitWidth: 34
                implicitHeight: 34
                enabled: DaemonState.daemonConnected && dock.hasOutput && !dock.busy
                hint: qsTr("下一张壁纸")
                onClicked: OutputStage.nextOutput(dock.outputName)
            }

            // 模式分段胶囊（视频 | 图片）
            Rectangle {
                height: 34
                implicitWidth: modeSegRow.implicitWidth + 6
                radius: 10
                color: App.Theme.pillBg
                border.color: App.Theme.borderSubtle

                RowLayout {
                    id: modeSegRow
                    anchors.centerIn: parent
                    spacing: 2

                    Button {
                        id: videoModeBtn
                        implicitHeight: 28
                        implicitWidth: vRow.implicitWidth + 18
                        enabled: DaemonState.daemonConnected && dock.hasOutput && !dock.busy
                        hoverEnabled: true
                        background: Rectangle {
                            radius: 8
                            color: dock.mode === "Video" ? App.Theme.surfaceElevated : (videoModeBtn.hovered ? App.Theme.cardHover : "transparent")
                            border.color: dock.mode === "Video" ? App.Theme.border : "transparent"
                        }
                        contentItem: RowLayout {
                            id: vRow
                            spacing: 5
                            UiIcon {
                                name: "video"
                                color: dock.mode === "Video" ? App.Theme.accent : App.Theme.textSecondary
                                Layout.preferredWidth: 13
                                Layout.preferredHeight: 13
                            }
                            Text {
                                text: qsTr("视频")
                                textFormat: Text.PlainText
                                color: dock.mode === "Video" ? App.Theme.text : App.Theme.textSecondary
                                font.pixelSize: 12
                                font.weight: dock.mode === "Video" ? Font.Medium : Font.Normal
                            }
                        }
                        onClicked: if (dock.mode !== "Video") OutputStage.setOutputMode(dock.outputName, "Video")
                    }

                    Button {
                        id: imageModeBtn
                        implicitHeight: 28
                        implicitWidth: iRow.implicitWidth + 18
                        enabled: DaemonState.daemonConnected && dock.hasOutput && !dock.busy
                        hoverEnabled: true
                        background: Rectangle {
                            radius: 8
                            color: dock.mode === "Image" ? App.Theme.surfaceElevated : (imageModeBtn.hovered ? App.Theme.cardHover : "transparent")
                            border.color: dock.mode === "Image" ? App.Theme.border : "transparent"
                        }
                        contentItem: RowLayout {
                            id: iRow
                            spacing: 5
                            UiIcon {
                                name: "image"
                                color: dock.mode === "Image" ? App.Theme.accent : App.Theme.textSecondary
                                Layout.preferredWidth: 13
                                Layout.preferredHeight: 13
                            }
                            Text {
                                text: qsTr("图片")
                                textFormat: Text.PlainText
                                color: dock.mode === "Image" ? App.Theme.text : App.Theme.textSecondary
                                font.pixelSize: 12
                                font.weight: dock.mode === "Image" ? Font.Medium : Font.Normal
                            }
                        }
                        onClicked: if (dock.mode !== "Image") OutputStage.setOutputMode(dock.outputName, "Image")
                    }
                }
            }
        }

        // 右区：轮换间隔、单屏选项弹层、前往画廊
        RowLayout {
            spacing: 8

            // 轮换间隔按钮
            UiButton {
                id: intervalBtn
                iconName: "clock"
                text: dock.formatIntervalLabel(dock.intervalSecs)
                kind: "outline"
                enabled: DaemonState.daemonConnected && dock.hasOutput
                hint: qsTr("调整此屏幕自动轮换间隔")
                onClicked: intervalPopup.visible ? intervalPopup.close() : intervalPopup.open()
            }

            // 单屏选项弹层按钮（主屏 / Fit / Decode / 启动模式覆盖）
            UiButton {
                id: optionsBtn
                visible: dock.multiOutputCapable
                iconName: "sliders"
                kind: optionsPopup.visible ? "tonal" : "outline"
                implicitWidth: 34
                implicitHeight: 34
                enabled: DaemonState.daemonConnected && dock.hasOutput
                hint: qsTr("此屏幕的专属显示与解码选项")
                onClicked: optionsPopup.visible ? optionsPopup.close() : optionsPopup.open()
            }

            // 去画廊为当前屏幕挑壁纸
            UiButton {
                iconName: "grid"
                text: qsTr("选壁纸")
                kind: "primary"
                enabled: dock.hasOutput
                hint: qsTr("在画廊中为 %1 挑选壁纸").arg(dock.outputName)
                onClicked: dock.openGalleryForOutput(dock.outputName)
            }
        }
    }

    // 轮换间隔选择弹层
    Popup {
        id: intervalPopup
        width: 224
        padding: 10
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        onAboutToShow: {
            const p = intervalBtn.mapToItem(dock, 0, 0)
            x = Math.max(8, Math.min(dock.width - width - 8, p.x + intervalBtn.width - width))
            y = -Math.max(height, implicitHeight) - 8
        }

        background: Rectangle {
            radius: 14
            color: App.Theme.surfaceElevated
            border.color: App.Theme.border
            border.width: 1
        }

        contentItem: ColumnLayout {
            spacing: 6

            Text {
                text: qsTr("%1 轮换间隔").arg(dock.outputName)
                textFormat: Text.PlainText
                color: App.Theme.textSecondary
                font.pixelSize: 11
                font.weight: Font.Medium
                Layout.leftMargin: 6
            }

            Repeater {
                model: [
                    { label: qsTr("关闭自动轮换（手动）"), secs: 0 },
                    { label: qsTr("每 1 分钟"), secs: 60 },
                    { label: qsTr("每 5 分钟"), secs: 300 },
                    { label: qsTr("每 10 分钟"), secs: 600 },
                    { label: qsTr("每 30 分钟"), secs: 1800 },
                    { label: qsTr("每 1 小时"), secs: 3600 }
                ]
                delegate: Button {
                    required property var modelData
                    readonly property bool active: dock.intervalSecs === modelData.secs
                    Layout.fillWidth: true
                    implicitHeight: 32
                    hoverEnabled: true
                    background: Rectangle {
                        radius: 8
                        color: active ? App.Theme.accentContainer : parent.hovered ? App.Theme.cardHover : "transparent"
                    }
                    contentItem: RowLayout {
                        spacing: 8
                        Text {
                            text: modelData.label
                            textFormat: Text.PlainText
                            color: active ? App.Theme.accent : App.Theme.text
                            font.pixelSize: 12
                            font.weight: active ? Font.Medium : Font.Normal
                            Layout.fillWidth: true
                        }
                        UiIcon {
                            visible: active
                            name: "check"
                            color: App.Theme.accent
                            Layout.preferredWidth: 13
                            Layout.preferredHeight: 13
                        }
                    }
                    onClicked: {
                        OutputStage.setOutputRotation(dock.outputName, modelData.secs)
                        intervalPopup.close()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: App.Theme.borderSubtle
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                TextField {
                    id: customMinsField
                    Layout.fillWidth: true
                    implicitHeight: 30
                    placeholderText: qsTr("自定义分钟数")
                    color: App.Theme.text
                    font.pixelSize: 12
                    validator: IntValidator { bottom: 1; top: 1440 }
                    background: Rectangle {
                        radius: 7
                        color: App.Theme.input
                        border.color: customMinsField.activeFocus ? App.Theme.accent : "transparent"
                    }
                    onAccepted: applyCustomBtn.clicked()
                }
                UiButton {
                    id: applyCustomBtn
                    text: qsTr("应用")
                    kind: "tonal"
                    implicitHeight: 30
                    enabled: customMinsField.text.trim().length > 0
                    onClicked: {
                        const mins = parseInt(customMinsField.text.trim(), 10)
                        if (mins > 0) {
                            OutputStage.setOutputRotation(dock.outputName, mins * 60)
                            customMinsField.text = ""
                            intervalPopup.close()
                        }
                    }
                }
            }
        }
    }

    // 单屏专属配置弹层（主屏 / Fit / Decode / 启动默认模式）
    Popup {
        id: optionsPopup
        width: 304
        padding: 14
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        onAboutToShow: {
            const p = optionsBtn.mapToItem(dock, 0, 0)
            x = Math.max(8, Math.min(dock.width - width - 8, p.x + optionsBtn.width - width))
            y = -Math.max(height, implicitHeight) - 8
        }

        background: Rectangle {
            radius: 14
            color: App.Theme.surfaceElevated
            border.color: App.Theme.border
            border.width: 1
        }

        contentItem: ColumnLayout {
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: qsTr("%1 屏幕选项").arg(dock.outputName)
                    textFormat: Text.PlainText
                    color: App.Theme.text
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
                UiButton {
                    iconName: "star"
                    iconFilled: dock.isPrimary
                    text: dock.isPrimary ? qsTr("当前主屏") : qsTr("设为主屏")
                    kind: dock.isPrimary ? "tonal" : "outline"
                    implicitHeight: 28
                    enabled: !dock.isPrimary && DaemonState.daemonConnected
                    onClicked: OutputStage.setPrimaryOutput(dock.outputName)
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: App.Theme.borderSubtle }

            // Fit 覆盖
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    text: qsTr("画面适配 (Fit)")
                    textFormat: Text.PlainText
                    color: App.Theme.textSecondary
                    font.pixelSize: 11
                }
                UiComboBox {
                    Layout.fillWidth: true
                    readonly property var vals: ["", "crop", "fit"]
                    model: [
                        qsTr("跟随全局设置"),
                        qsTr("裁剪填满 (crop)"),
                        qsTr("完整适应 (fit)")
                    ]
                    currentIndex: Math.max(0, vals.indexOf(dock.fitOverride))
                    onActivated: OutputStage.setOutputFitOverride(dock.outputName, vals[index])
                }
            }

            // Decode 覆盖
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    text: qsTr("视频解码策略")
                    textFormat: Text.PlainText
                    color: App.Theme.textSecondary
                    font.pixelSize: 11
                }
                UiComboBox {
                    Layout.fillWidth: true
                    readonly property var vals: ["", "auto", "vulkan", "software"]
                    model: [
                        qsTr("跟随全局设置"),
                        qsTr("自动选择 (auto)"),
                        qsTr("Vulkan 硬件解码"),
                        qsTr("软件解码 (CPU)")
                    ]
                    currentIndex: Math.max(0, vals.indexOf(dock.decodeOverride))
                    onActivated: OutputStage.setOutputDecodeOverride(dock.outputName, vals[index])
                }
            }

            // 默认启动模式覆盖
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    text: qsTr("启动默认模式")
                    textFormat: Text.PlainText
                    color: App.Theme.textSecondary
                    font.pixelSize: 11
                }
                UiComboBox {
                    Layout.fillWidth: true
                    readonly property var vals: ["", "Video", "Image"]
                    model: [
                        qsTr("跟随全局设置"),
                        qsTr("视频模式 (Video)"),
                        qsTr("图片模式 (Image)")
                    ]
                    currentIndex: Math.max(0, vals.indexOf(dock.modeOverride))
                    onActivated: OutputStage.setOutputModeOverride(dock.outputName, vals[index])
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: App.Theme.borderSubtle }

            UiButton {
                Layout.fillWidth: true
                text: qsTr("查看引擎诊断与统计 →")
                iconName: "engine"
                kind: "flat"
                onClicked: {
                    optionsPopup.close()
                    dock.openDiagnosticsRequested()
                }
            }
        }
    }
}
