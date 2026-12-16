import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".." as App
import "../components"

/// 桌面主页（Screens）：可视化多屏布局画布 + 焦点屏幕悬浮控制栏 + 轻量化状态耳语条
Item {
    id: page

    signal openGalleryForOutput(string outputName)
    signal openSettingsSection(int sectionIndex)

    readonly property bool connected: DaemonState.daemonConnected
    readonly property bool nativeBackendAvailable: {
        const list = Frontend.engineInfo.backends || []
        for (let i = 0; i < list.length; ++i) {
            if (list[i].id === "native" && list[i].available)
                return true
        }
        return false
    }

    function engineWhisper() {
        const active = String(Frontend.engineInfo.active_backend || DaemonState.engine || "")
        const item = OutputStage.selectedItem || ({})
        const dec = String(item.decoder || "")
        if (active === "native") {
            if (dec === "vulkan")
                return qsTr("原生引擎 · Vulkan 硬件解码")
            if (dec === "software")
                return qsTr("原生引擎 · 软件解码")
            return qsTr("原生渲染引擎")
        }
        return active.length > 0 ? qsTr("外部后端 · %1").arg(active) : qsTr("等待渲染引擎")
    }

    function vramWhisper() {
        if (OutputStage.hasAnyVramDegraded || DaemonState.vramDegraded)
            return qsTr("显存保护已降级")
        if (DaemonState.vramTotalMb > 0) {
            const pct = Math.round((DaemonState.vramUsedMb * 100.0) / DaemonState.vramTotalMb)
            return qsTr("显存占用 %1%").arg(pct)
        }
        return ConfigManager.vramEnabled ? qsTr("显存保护已开启") : qsTr("显存保护未开启")
    }

    // 离线英雄态（平和引导，不压迫）
    Item {
        anchors.fill: parent
        visible: !page.connected

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(440, parent.width - 48)
            implicitHeight: offlineCol.implicitHeight + 48
            radius: App.Theme.radiusXl
            color: App.Theme.surface
            border.color: App.Theme.border

            ColumnLayout {
                id: offlineCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 24
                spacing: 14

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 56
                    height: 56
                    radius: 28
                    color: App.Theme.accentContainer
                    UiIcon {
                        anchors.centerIn: parent
                        name: "monitor"
                        color: App.Theme.accent
                        width: 26
                        height: 26
                    }
                }

                Text {
                    text: qsTr("正在等待 lianwalld 服务")
                    textFormat: Text.PlainText
                    color: App.Theme.text
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                }

                Text {
                    text: qsTr("壁纸守护进程尚未连接。你可以立即启动用户服务，或在应用自动重连前先调整界面偏好。")
                    textFormat: Text.PlainText
                    color: App.Theme.textSecondary
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 6
                    spacing: 10

                    UiButton {
                        text: qsTr("启动服务")
                        iconName: "play"
                        kind: "primary"
                        onClicked: LianwallApp.runSystemdCommand("start")
                    }

                    UiButton {
                        text: qsTr("重启服务")
                        iconName: "refresh"
                        kind: "outline"
                        onClicked: LianwallApp.runSystemdCommand("restart")
                    }
                }
            }
        }
    }

    // 已连接的多屏可视化工作区
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.topMargin: 16
        anchors.bottomMargin: 14
        spacing: 14
        visible: page.connected

        // 顶部标题与批量操作行
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    spacing: 10
                    Text {
                        text: qsTr("我的桌面")
                        textFormat: Text.PlainText
                        color: App.Theme.text
                        font.pixelSize: App.Theme.fontSizePageTitle
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        height: 22
                        implicitWidth: topoText.implicitWidth + 14
                        radius: 11
                        color: OutputStage.multiOutputCapable ? App.Theme.accentContainer : App.Theme.input
                        Text {
                            id: topoText
                            anchors.centerIn: parent
                            text: OutputStage.multiOutputCapable
                                ? qsTr("%1 台显示器 · 独立多屏").arg(OutputStage.count)
                                : qsTr("单屏统一模式")
                            textFormat: Text.PlainText
                            color: OutputStage.multiOutputCapable ? App.Theme.accent : App.Theme.textSecondary
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }
                }
            }

            // 多屏批量联动按钮（仅在原生多屏且多台显示器时展示）
            RowLayout {
                spacing: 8
                visible: OutputStage.multiOutputCapable && OutputStage.count > 1

                UiButton {
                    iconName: "prev"
                    text: qsTr("全部上一张")
                    kind: "outline"
                    enabled: !OutputStage.batchBusy
                    onClicked: OutputStage.stepAllOutputs(true)
                }

                UiButton {
                    iconName: "next"
                    text: qsTr("全部下一张")
                    kind: "tonal"
                    enabled: !OutputStage.batchBusy
                    onClicked: OutputStage.stepAllOutputs(false)
                }
            }

            UiButton {
                iconName: "refresh"
                kind: "flat"
                implicitWidth: 34
                implicitHeight: 34
                hint: qsTr("重新检测显示器与播放状态")
                onClicked: OutputStage.refresh()
            }
        }

        // 外部后端升级多屏温和提示条（仅外部后端 + 检测到多台显示器时出现）
        Rectangle {
            visible: OutputStage.externalBackendActive && OutputStage.detectedMonitorCount > 1
            Layout.fillWidth: true
            implicitHeight: upgradeRow.implicitHeight + 18
            radius: App.Theme.radiusMedium
            color: App.Theme.accentContainer
            border.color: App.Theme.border

            RowLayout {
                id: upgradeRow
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 9
                anchors.bottomMargin: 9
                spacing: 12

                UiIcon {
                    name: "sparkle"
                    color: App.Theme.accent
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                }

                Text {
                    text: qsTr("检测到 %1 台显示器，但当前使用外部后端。切换至原生渲染即可每屏独立控制壁纸与轮换节奏。")
                        .arg(OutputStage.detectedMonitorCount)
                    textFormat: Text.PlainText
                    color: App.Theme.text
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }

                UiButton {
                    visible: page.nativeBackendAvailable
                    text: qsTr("启用原生多屏")
                    kind: "primary"
                    implicitHeight: 30
                    onClicked: OutputStage.switchToNativeMultiOutput()
                }
            }
        }

        // 视觉核心：多屏拓扑画布
        ScreenStage {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 240
            model: OutputStage
            selectedOutput: OutputStage.selectedOutput
            thumbnailToken: WallpaperModel.refreshToken
            onOutputSelected: function(name) { OutputStage.selectOutput(name) }
            onOpenGalleryForOutput: function(name) { page.openGalleryForOutput(name) }
        }

        // 焦点屏幕悬浮控制栏
        ScreenDock {
            Layout.fillWidth: true
            item: OutputStage.selectedItem
            multiOutputCapable: OutputStage.multiOutputCapable
            thumbnailToken: WallpaperModel.refreshToken
            onOpenGalleryForOutput: function(name) { page.openGalleryForOutput(name) }
            onOpenDiagnosticsRequested: page.openSettingsSection(4)
        }

        // 底部轻量化状态耳语条（不喧宾夺主，可点击直达对应设置分区）
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            spacing: 14

            // 引擎耳语
            MouseArea {
                implicitWidth: engineRow.implicitWidth + 10
                implicitHeight: 24
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.openSettingsSection(4)

                RowLayout {
                    id: engineRow
                    anchors.centerIn: parent
                    spacing: 5
                    UiIcon {
                        name: "engine"
                        color: App.Theme.textSecondary
                        Layout.preferredWidth: 12
                        Layout.preferredHeight: 12
                    }
                    Text {
                        text: page.engineWhisper()
                        textFormat: Text.PlainText
                        color: parent.parent.containsMouse ? App.Theme.accent : App.Theme.textSecondary
                        font.pixelSize: 11
                    }
                }
            }

            // VRAM 状态耳语
            MouseArea {
                implicitWidth: vramRow.implicitWidth + 10
                implicitHeight: 24
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.openSettingsSection(2)

                RowLayout {
                    id: vramRow
                    anchors.centerIn: parent
                    spacing: 5
                    UiIcon {
                        name: (OutputStage.hasAnyVramDegraded || DaemonState.vramDegraded) ? "warning" : "shield"
                        color: (OutputStage.hasAnyVramDegraded || DaemonState.vramDegraded)
                            ? App.Theme.warning
                            : App.Theme.textSecondary
                        Layout.preferredWidth: 12
                        Layout.preferredHeight: 12
                    }
                    Text {
                        text: page.vramWhisper()
                        textFormat: Text.PlainText
                        color: (OutputStage.hasAnyVramDegraded || DaemonState.vramDegraded)
                            ? App.Theme.warning
                            : parent.parent.containsMouse ? App.Theme.accent : App.Theme.textSecondary
                        font.pixelSize: 11
                    }
                }
            }

            // 下次时段提示
            RowLayout {
                visible: DaemonState.nextTimePoint.length > 0
                spacing: 5
                UiIcon {
                    name: "clock"
                    color: App.Theme.textSecondary
                    Layout.preferredWidth: 12
                    Layout.preferredHeight: 12
                }
                Text {
                    text: qsTr("下次时段 %1").arg(DaemonState.nextTimePoint)
                    textFormat: Text.PlainText
                    color: App.Theme.textSecondary
                    font.pixelSize: 11
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                visible: DaemonState.totalWallpapers > 0
                text: qsTr("库内 %1 张壁纸").arg(DaemonState.totalWallpapers)
                textFormat: Text.PlainText
                color: App.Theme.textSecondary
                font.pixelSize: 11
            }
        }
    }
}
