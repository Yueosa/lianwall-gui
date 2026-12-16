import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".." as App

/// 画廊右侧详情抽屉：不打断画廊浏览，查看分辨率/排班/统计并一键投送到任意屏幕
Rectangle {
    id: drawer

    property bool open: false
    property string wallpaperPath: ""
    property string targetOutput: OutputStage.selectedOutput
    property int thumbnailToken: WallpaperModel.refreshToken

    signal closeRequested()
    signal castToOutput(string outputName, string path)
    signal copiedToast(string text)

    property var info: ({})
    function reloadInfo() {
        info = wallpaperPath.length > 0 ? WallpaperModel.itemInfoByPath(wallpaperPath) : ({})
    }

    onWallpaperPathChanged: reloadInfo()
    onOpenChanged: if (open) reloadInfo()

    Connections {
        target: WallpaperModel
        function onMetadataChanged() { drawer.reloadInfo() }
        function onCountChanged() { drawer.reloadInfo() }
        function onDataChanged() { drawer.reloadInfo() }
    }

    readonly property bool isVideo: Boolean(info.isVideo)
    readonly property bool favorite: Boolean(info.favorite)
    readonly property bool locked: Boolean(info.locked)
    readonly property bool inCooldown: Boolean(info.inCooldown)
    readonly property bool outsideSchedule: Boolean(info.outsideSchedule)
    readonly property int wWidth: Number(info.width) || 0
    readonly property int wHeight: Number(info.height) || 0
    readonly property string orientation: String(info.orientation || "")
    readonly property int playCount: Number(info.playCount) || 0
    readonly property int displaySeconds: Number(info.displaySeconds) || 0
    readonly property var timeConstraints: info.timeConstraints || []
    readonly property var activeOutputs: info.activeOutputs || []
    readonly property string filename: String(info.filename || "")
    readonly property string title: {
        if (!filename.length) return ""
        const dot = filename.lastIndexOf(".")
        return dot > 0 ? filename.slice(0, dot) : filename
    }

    function formatDuration(secs) {
        if (secs <= 0)
            return qsTr("尚未播放")
        const h = Math.floor(secs / 3600)
        const m = Math.floor((secs % 3600) / 60)
        if (h > 0)
            return qsTr("%1 小时 %2 分钟").arg(h).arg(m)
        if (m > 0)
            return qsTr("%1 分钟").arg(m)
        return qsTr("%1 秒").arg(secs)
    }

    function orientationLabel(ori) {
        if (ori === "portrait") return qsTr("竖屏")
        if (ori === "landscape") return qsTr("横屏")
        if (ori === "square") return qsTr("方形")
        return ""
    }

    function parentDir(path) {
        const idx = path.lastIndexOf("/")
        return idx > 0 ? path.slice(0, idx) : path
    }

    color: App.Theme.surfaceElevated
    border.color: App.Theme.border
    border.width: 1
    radius: App.Theme.radiusLarge
    clip: true

    // 隐藏剪贴板辅助输入
    TextEdit {
        id: clipboardHelper
        visible: false
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // 顶部栏
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 8

            Text {
                text: qsTr("壁纸详情")
                textFormat: Text.PlainText
                color: App.Theme.text
                font.pixelSize: 14
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }

            UiButton {
                iconName: "close"
                kind: "flat"
                implicitWidth: 30
                implicitHeight: 30
                hint: qsTr("关闭详情")
                onClicked: drawer.closeRequested()
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: App.Theme.borderSubtle }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: detailCol.implicitHeight + 28
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: StyledScrollBar {}

            ColumnLayout {
                id: detailCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 14

                // 真实比例预览卡
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: drawer.orientation === "portrait" ? 236 : 186
                    radius: 12
                    color: App.Theme.bezel
                    clip: true

                    Image {
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 640
                        sourceSize.height: 480
                        source: drawer.wallpaperPath.length > 0
                            ? ("image://thumbnail/" + encodeURIComponent(drawer.wallpaperPath) + "?t=" + drawer.thumbnailToken)
                            : ""
                    }

                    // 左上角媒体与尺寸徽标
                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.margins: 8
                        height: 22
                        implicitWidth: badgeRow.implicitWidth + 12
                        radius: 11
                        color: App.Theme.glassBg
                        border.color: App.Theme.glassBorder

                        RowLayout {
                            id: badgeRow
                            anchors.centerIn: parent
                            spacing: 5
                            UiIcon {
                                name: drawer.isVideo ? "video" : "image"
                                color: "#FFFFFF"
                                Layout.preferredWidth: 11
                                Layout.preferredHeight: 11
                            }
                            Text {
                                text: {
                                    const m = drawer.isVideo ? qsTr("视频") : qsTr("图片")
                                    const dim = (drawer.wWidth > 0 && drawer.wHeight > 0)
                                        ? (" · " + drawer.wWidth + "×" + drawer.wHeight)
                                        : ""
                                    return m + dim
                                }
                                textFormat: Text.PlainText
                                color: "#F2FFFFFF"
                                font.pixelSize: 10
                            }
                        }
                    }
                }

                // 标题与状态标签
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: drawer.title.length > 0 ? drawer.title : drawer.filename
                        textFormat: Text.PlainText
                        color: App.Theme.text
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: drawer.activeOutputs
                            delegate: Rectangle {
                                required property string modelData
                                height: 22
                                implicitWidth: activeOutTxt.implicitWidth + 14
                                radius: 11
                                color: App.Theme.accentContainer
                                Text {
                                    id: activeOutTxt
                                    anchors.centerIn: parent
                                    text: qsTr("正在 %1 显示").arg(modelData)
                                    textFormat: Text.PlainText
                                    color: App.Theme.accent
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }
                            }
                        }

                        Rectangle {
                            visible: drawer.orientationLabel(drawer.orientation).length > 0
                            height: 22
                            implicitWidth: oriTxt.implicitWidth + 14
                            radius: 11
                            color: App.Theme.input
                            Text {
                                id: oriTxt
                                anchors.centerIn: parent
                                text: drawer.orientationLabel(drawer.orientation)
                                textFormat: Text.PlainText
                                color: App.Theme.textSecondary
                                font.pixelSize: 10
                            }
                        }

                        Rectangle {
                            visible: drawer.locked
                            height: 22
                            implicitWidth: lockTxt.implicitWidth + 14
                            radius: 11
                            color: App.Theme.warningContainer
                            Text {
                                id: lockTxt
                                anchors.centerIn: parent
                                text: qsTr("已排除轮换")
                                textFormat: Text.PlainText
                                color: App.Theme.warning
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }

                        Rectangle {
                            visible: drawer.outsideSchedule
                            height: 22
                            implicitWidth: schedTxt.implicitWidth + 14
                            radius: 11
                            color: App.Theme.input
                            Text {
                                id: schedTxt
                                anchors.centerIn: parent
                                text: qsTr("当前时段外")
                                textFormat: Text.PlainText
                                color: App.Theme.textSecondary
                                font.pixelSize: 10
                            }
                        }
                    }
                }

                // 投送到指定屏幕
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: qsTr("投送到屏幕")
                        textFormat: Text.PlainText
                        color: App.Theme.textSecondary
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Repeater {
                        model: OutputStage
                        delegate: Rectangle {
                            required property string outputName
                            required property string outputOrientation
                            required property bool outputIsPrimary
                            required property string outputCurrentPath
                            required property string outputEffectiveFit
                            required property bool outputBusy

                            readonly property bool isCurrentHere: outputCurrentPath === drawer.wallpaperPath
                            readonly property bool isTarget: outputName === drawer.targetOutput
                            readonly property bool orientationMismatch: drawer.orientation.length > 0
                                && drawer.orientation !== "square"
                                && outputOrientation !== "square"
                                && drawer.orientation !== outputOrientation

                            Layout.fillWidth: true
                            implicitHeight: castRow.implicitHeight + 16
                            radius: 10
                            color: isCurrentHere
                                ? App.Theme.accentContainer
                                : castHover.containsMouse
                                    ? App.Theme.cardHover
                                    : App.Theme.surface
                            border.color: isTarget ? App.Theme.accent : App.Theme.borderSubtle
                            border.width: 1

                            RowLayout {
                                id: castRow
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                anchors.topMargin: 8
                                anchors.bottomMargin: 8
                                spacing: 10

                                UiIcon {
                                    name: outputOrientation === "portrait" ? "portrait" : "monitor"
                                    color: isCurrentHere || isTarget ? App.Theme.accent : App.Theme.textSecondary
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    RowLayout {
                                        spacing: 5
                                        Text {
                                            text: outputName
                                            textFormat: Text.PlainText
                                            color: App.Theme.text
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }
                                        Text {
                                            visible: outputIsPrimary
                                            text: qsTr("主屏")
                                            textFormat: Text.PlainText
                                            color: App.Theme.accent
                                            font.pixelSize: 10
                                        }
                                    }
                                    Text {
                                        visible: orientationMismatch
                                        text: qsTr("方向不同 · 将按 %1 适配").arg(outputEffectiveFit)
                                        textFormat: Text.PlainText
                                        color: App.Theme.textSecondary
                                        font.pixelSize: 10
                                    }
                                }

                                Text {
                                    text: outputBusy
                                        ? qsTr("应用中…")
                                        : isCurrentHere
                                            ? qsTr("显示中")
                                            : qsTr("投送")
                                    textFormat: Text.PlainText
                                    color: isCurrentHere ? App.Theme.accent : App.Theme.textSecondary
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }

                            MouseArea {
                                id: castHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                enabled: DaemonState.daemonConnected && !outputBusy
                                onClicked: drawer.castToOutput(outputName, drawer.wallpaperPath)
                            }
                        }
                    }
                }

                // 收藏与轮换排除操作
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    UiButton {
                        Layout.fillWidth: true
                        iconName: "heart"
                        iconFilled: drawer.favorite
                        text: drawer.favorite ? qsTr("已收藏") : qsTr("收藏")
                        kind: drawer.favorite ? "tonal" : "outline"
                        enabled: DaemonState.daemonConnected && WallpaperModel.metadataAvailable
                            && WallpaperModel.pendingFavorites.indexOf(drawer.wallpaperPath) < 0
                        onClicked: WallpaperModel.setFavorite(drawer.wallpaperPath, !drawer.favorite)
                    }

                    UiButton {
                        Layout.fillWidth: true
                        iconName: drawer.locked ? "unlock" : "lock"
                        text: drawer.locked ? qsTr("恢复轮换") : qsTr("排除轮换")
                        kind: drawer.locked ? "tonal" : "outline"
                        enabled: DaemonState.daemonConnected
                        onClicked: WallpaperModel.toggleLockByPath(drawer.wallpaperPath)
                    }
                }

                // 统计与时间排班摘要
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: statsCol.implicitHeight + 20
                    radius: 10
                    color: App.Theme.surface
                    border.color: App.Theme.borderSubtle

                    ColumnLayout {
                        id: statsCol
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: qsTr("播放次数")
                                textFormat: Text.PlainText
                                color: App.Theme.textSecondary
                                font.pixelSize: 11
                                Layout.fillWidth: true
                            }
                            Text {
                                text: WallpaperModel.metadataAvailable ? qsTr("%1 次").arg(drawer.playCount) : "—"
                                textFormat: Text.PlainText
                                color: App.Theme.text
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: qsTr("累计展示")
                                textFormat: Text.PlainText
                                color: App.Theme.textSecondary
                                font.pixelSize: 11
                                Layout.fillWidth: true
                            }
                            Text {
                                text: WallpaperModel.metadataAvailable ? drawer.formatDuration(drawer.displaySeconds) : "—"
                                textFormat: Text.PlainText
                                color: App.Theme.text
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            visible: drawer.timeConstraints.length > 0
                            Text {
                                text: qsTr("时段约束")
                                textFormat: Text.PlainText
                                color: App.Theme.textSecondary
                                font.pixelSize: 11
                                Layout.fillWidth: true
                            }
                            Text {
                                text: drawer.timeConstraints.join(", ")
                                textFormat: Text.PlainText
                                color: App.Theme.text
                                font.pixelSize: 11
                                font.family: "monospace"
                            }
                        }
                    }
                }

                // 文件操作
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    UiButton {
                        Layout.fillWidth: true
                        iconName: "folder"
                        text: qsTr("打开目录")
                        kind: "flat"
                        onClicked: ConfigManager.openDirectory(drawer.parentDir(drawer.wallpaperPath))
                    }

                    UiButton {
                        Layout.fillWidth: true
                        iconName: "copy"
                        text: qsTr("复制路径")
                        kind: "flat"
                        onClicked: {
                            clipboardHelper.text = drawer.wallpaperPath
                            clipboardHelper.selectAll()
                            clipboardHelper.copy()
                            drawer.copiedToast(qsTr("已复制壁纸路径"))
                        }
                    }
                }
            }
        }
    }
}
