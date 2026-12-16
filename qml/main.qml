import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LianwallGui
import "." as App
import "components" as C
import "pages" as Pages

ApplicationWindow {
    id: root
    objectName: "mainWindow"
    width: Math.min(1160, Screen.desktopAvailableWidth)
    height: Math.min(720, Screen.desktopAvailableHeight)
    minimumWidth: 820
    minimumHeight: 560
    visible: false
    title: "LianWall"
    font.pixelSize: 13
    color: App.Theme.canvas

    palette.window: App.Theme.surface
    palette.windowText: App.Theme.text
    palette.text: App.Theme.text
    palette.base: App.Theme.input
    palette.button: App.Theme.surface
    palette.placeholderText: App.Theme.textSecondary
    palette.buttonText: App.Theme.text
    palette.highlight: App.Theme.accent
    palette.highlightedText: App.Theme.textOnAccent

    property int currentPage: 0   // 0=桌面 Screens, 1=画廊 Gallery, 2=设置 Settings
    property bool toastIsError: false

    function notify(message, isError) {
        if (!message || !message.length)
            return
        toastIsError = Boolean(isError)
        toastLabel.text = message
        toast.open()
        toastTimer.interval = toastIsError ? 6000 : 3400
        toastTimer.restart()
    }

    function openGalleryFor(outputName) {
        currentPage = 1
        galleryPage.activateForOutput(outputName)
    }

    onCurrentPageChanged: {
        if (currentPage === 1 && !galleryPage.initialized)
            galleryPage.activateForOutput(OutputStage.selectedOutput)
    }

    onClosing: function(close) {
        close.accepted = false
        LianwallApp.hideMainWindow()
    }

    onVisibleChanged: {
        if (visible && DaemonState.daemonConnected) {
            DaemonState.refresh()
            OutputStage.refresh()
        }
    }

    Component.onCompleted: {
        App.Theme.current = ConfigManager.theme
        App.Theme.accentScheme = ConfigManager.accentColor
    }

    Connections {
        target: ConfigManager
        function onThemeChanged(theme) { App.Theme.current = theme }
        function onAccentColorChanged(accent) { App.Theme.accentScheme = accent }
    }

    Connections {
        target: DaemonState
        function onDaemonError(code, message, recoverable) {
            if (code !== "connection_lost")
                root.notify(message, true)
        }
    }

    Connections {
        target: OutputStage
        function onToastMessage(message, isError) {
            root.notify(message, isError)
        }
    }

    // 顶部三空间导航栏
    header: Rectangle {
        height: 56
        color: App.Theme.surface

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: App.Theme.borderSubtle
        }

        // 左区：品牌标识 + 静默健康状态圆点
        RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Image {
                source: "qrc:/icons/lianwall.png"
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            Text {
                text: "LianWall"
                textFormat: Text.PlainText
                color: App.Theme.text
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }

            Rectangle {
                id: healthDot
                width: 8
                height: 8
                radius: 4
                color: !DaemonState.daemonConnected
                    ? App.Theme.textDisabled
                    : (OutputStage.hasAnyVramDegraded || DaemonState.vramDegraded)
                        ? App.Theme.warning
                        : App.Theme.success

                MouseArea {
                    id: dotHover
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                }
                C.UiToolTip {
                    visible: dotHover.containsMouse
                    text: !DaemonState.daemonConnected
                        ? qsTr("守护进程未连接")
                        : (OutputStage.hasAnyVramDegraded || DaemonState.vramDegraded)
                            ? qsTr("守护进程运行中 · 显存保护已降级")
                            : qsTr("守护进程已连接")
                }
            }
        }

        // 中区：三空间分段胶囊（桌面 | 画廊 | 设置）
        Rectangle {
            anchors.centerIn: parent
            height: 38
            width: navPillRow.implicitWidth + 8
            radius: 19
            color: App.Theme.pillBg
            border.color: App.Theme.borderSubtle

            RowLayout {
                id: navPillRow
                anchors.centerIn: parent
                spacing: 4

                Repeater {
                    model: [
                        { icon: "monitor", label: qsTr("桌面") },
                        { icon: "grid", label: qsTr("画廊") },
                        { icon: "settings", label: qsTr("设置") }
                    ]
                    delegate: Button {
                        id: tab
                        required property int index
                        required property var modelData
                        readonly property bool active: root.currentPage === index

                        objectName: "tab_" + index
                        implicitHeight: 30
                        implicitWidth: Math.max(88, tabContent.implicitWidth + 28)
                        hoverEnabled: true

                        background: Rectangle {
                            radius: 15
                            color: tab.active
                                ? App.Theme.surfaceElevated
                                : tab.hovered
                                    ? App.Theme.cardHover
                                    : "transparent"
                            border.color: tab.active ? App.Theme.border : "transparent"
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }

                        contentItem: RowLayout {
                            id: tabContent
                            spacing: 6
                            C.UiIcon {
                                name: tab.modelData.icon
                                color: tab.active ? App.Theme.accent : App.Theme.textSecondary
                                Layout.preferredWidth: 15
                                Layout.preferredHeight: 15
                            }
                            Text {
                                text: tab.modelData.label
                                textFormat: Text.PlainText
                                font.pixelSize: 13
                                font.weight: tab.active ? Font.DemiBold : Font.Normal
                                color: tab.active ? App.Theme.text : App.Theme.textSecondary
                            }
                        }

                        onClicked: root.currentPage = index
                        Keys.onRightPressed: root.currentPage = (index + 1) % 3
                        Keys.onLeftPressed: root.currentPage = (index + 2) % 3
                    }
                }
            }
        }

        // 右区：深浅主题快捷切换 + 圆角更多菜单
        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            C.UiButton {
                iconName: App.Theme.isDark ? "sun" : "moon"
                kind: "flat"
                implicitWidth: 34
                implicitHeight: 34
                hint: qsTr("切换深浅主题")
                onClicked: ConfigManager.setTheme(App.Theme.isDark ? "lian" : "lian-dark")
            }

            C.UiButton {
                id: menuButton
                iconName: "more"
                kind: appMenu.visible ? "tonal" : "flat"
                implicitWidth: 34
                implicitHeight: 34
                hint: qsTr("应用菜单")
                onClicked: appMenu.visible ? appMenu.close() : appMenu.open()
            }
        }
    }

    // 三空间主视图
    StackLayout {
        anchors.fill: parent
        currentIndex: root.currentPage

        Pages.ScreensPage {
            id: screensPage
            onOpenGalleryForOutput: function(name) { root.openGalleryFor(name) }
            onOpenSettingsSection: function(sectionIndex) {
                settingsPage.section = sectionIndex
                root.currentPage = 2
            }
        }

        Pages.GalleryPage {
            id: galleryPage
            onToastRequested: function(msg, isError) { root.notify(msg, isError) }
        }

        Pages.SettingsPage {
            id: settingsPage
            onToastRequested: function(msg, isError) { root.notify(msg, isError) }
        }
    }

    Shortcut { sequence: "Alt+1"; onActivated: root.currentPage = 0 }
    Shortcut { sequence: "Alt+2"; onActivated: root.currentPage = 1 }
    Shortcut { sequence: "Alt+3"; onActivated: root.currentPage = 2 }

    // 圆角溢出应用菜单（修复 v2 直角菜单观感）
    Popup {
        id: appMenu
        parent: Overlay.overlay
        width: 204
        padding: 8
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        onAboutToShow: {
            const p = menuButton.mapToItem(Overlay.overlay, 0, menuButton.height + 8)
            x = Math.min(root.width - width - 12, Math.max(12, p.x + menuButton.width - width))
            y = p.y
        }

        background: Rectangle {
            radius: 14
            color: App.Theme.surfaceElevated
            border.color: App.Theme.border
            border.width: 1
        }

        contentItem: ColumnLayout {
            spacing: 2

            component MenuAction: Button {
                id: item
                property string iconName: ""
                property bool danger: false
                Layout.fillWidth: true
                implicitHeight: 36
                hoverEnabled: true
                opacity: enabled ? 1.0 : 0.45

                background: Rectangle {
                    radius: 9
                    color: item.hovered
                        ? (item.danger ? App.Theme.errorContainer : App.Theme.cardHover)
                        : "transparent"
                }

                contentItem: RowLayout {
                    spacing: 10
                    C.UiIcon {
                        visible: item.iconName.length > 0
                        name: item.iconName
                        color: item.danger ? App.Theme.error : App.Theme.textSecondary
                        Layout.preferredWidth: 15
                        Layout.preferredHeight: 15
                        Layout.leftMargin: 4
                    }
                    Text {
                        text: item.text
                        textFormat: Text.PlainText
                        color: item.danger ? App.Theme.error : App.Theme.text
                        font.pixelSize: 12
                        Layout.fillWidth: true
                    }
                }
            }

            MenuAction {
                iconName: "refresh"
                text: qsTr("重新扫描壁纸")
                enabled: DaemonState.daemonConnected
                onClicked: {
                    appMenu.close()
                    LianwallApp.daemonRescan()
                    root.notify(qsTr("已触发壁纸库重新扫描"), false)
                }
            }

            MenuAction {
                iconName: "bolt"
                text: qsTr("重载配置")
                enabled: DaemonState.daemonConnected
                onClicked: {
                    appMenu.close()
                    LianwallApp.daemonReloadConfig()
                    root.notify(qsTr("已重载守护进程配置"), false)
                }
            }

            MenuAction {
                iconName: "engine"
                text: qsTr("重启服务")
                enabled: DaemonState.daemonConnected
                onClicked: {
                    appMenu.close()
                    LianwallApp.restartService()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                height: 1
                color: App.Theme.borderSubtle
            }

            MenuAction {
                iconName: "info"
                text: qsTr("关于 LianWall")
                onClicked: {
                    appMenu.close()
                    aboutDialog.open()
                }
            }

            MenuAction {
                iconName: "close"
                text: qsTr("退出 GUI 与服务")
                danger: true
                onClicked: {
                    appMenu.close()
                    LianwallApp.quit()
                }
            }
        }
    }

    // 关于弹窗
    Popup {
        id: aboutDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(440, root.width - 48)
        padding: 24
        modal: true
        focus: true

        background: Rectangle {
            color: App.Theme.surfaceElevated
            radius: 18
            border.color: App.Theme.border
        }

        contentItem: ColumnLayout {
            spacing: 16

            RowLayout {
                spacing: 16
                Image {
                    source: "qrc:/icons/lianwall.png"
                    Layout.preferredWidth: 54
                    Layout.preferredHeight: 54
                    fillMode: Image.PreserveAspectFit
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: "LianWall"
                        textFormat: Text.PlainText
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                        color: App.Theme.text
                    }
                    Text {
                        text: "GUI v" + AppVersion + "  ·  " + AppAuthor
                        textFormat: Text.PlainText
                        color: App.Theme.textSecondary
                        font.pixelSize: 12
                    }
                }
            }

            Text {
                text: qsTr("Wayland 多屏动态与静态壁纸桌面客户端，配合 lianwalld v7.0.0 提供独立多屏拓扑控制与画廊体验。")
                textFormat: Text.PlainText
                color: App.Theme.textSecondary
                font.pixelSize: 12
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: App.Theme.borderSubtle }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                C.UiButton {
                    text: "GitHub · Daemon"
                    onClicked: Qt.openUrlExternally(AppGitHubDaemon)
                }
                C.UiButton {
                    text: "GitHub · GUI"
                    onClicked: Qt.openUrlExternally(AppGitHubGui)
                }
                Item { Layout.fillWidth: true }
                C.UiButton {
                    text: qsTr("关闭")
                    kind: "tonal"
                    onClicked: aboutDialog.close()
                }
            }
        }
    }

    // 底部柔和通知 Toast
    Popup {
        id: toast
        parent: Overlay.overlay
        x: Math.round((root.width - width) / 2)
        y: root.height - height - 22
        width: Math.min(root.width - 64, Math.max(240, toastLabel.implicitWidth + 44))
        padding: 12
        modal: false
        closePolicy: Popup.NoAutoClose

        background: Rectangle {
            radius: 12
            color: root.toastIsError ? App.Theme.errorContainer : App.Theme.surfaceElevated
            border.color: root.toastIsError ? App.Theme.error : App.Theme.border
            border.width: 1
        }

        contentItem: RowLayout {
            spacing: 8
            C.UiIcon {
                name: root.toastIsError ? "warning" : "check"
                color: root.toastIsError ? App.Theme.error : App.Theme.accent
                Layout.preferredWidth: 15
                Layout.preferredHeight: 15
            }
            Text {
                id: toastLabel
                textFormat: Text.PlainText
                color: root.toastIsError ? App.Theme.error : App.Theme.text
                font.pixelSize: 12
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
    }

    Timer {
        id: toastTimer
        interval: 3400
        onTriggered: toast.close()
    }
}
