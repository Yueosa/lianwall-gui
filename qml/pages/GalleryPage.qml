import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".." as App
import "../components"

/// 画廊页（Gallery）：无框沉浸壁纸瀑布、目标屏幕同步投送、方向智能适配与右侧详情抽屉
Item {
    id: page

    property string targetOutput: OutputStage.selectedOutput
    property bool smartMatchOrientation: false
    property string inspectedPath: ""
    property string activeMediaMode: "Video"
    property bool initialized: false

    signal toastRequested(string message, bool isError)

    readonly property var targetInfo: targetOutput.length > 0
        ? OutputStage.outputInfo(targetOutput)
        : OutputStage.selectedItem
    readonly property string targetOrientation: String(targetInfo.orientation || "landscape")
    readonly property bool portraitGridMode: {
        if (WallpaperFilterModel.orientationFilter === "portrait")
            return true
        if (smartMatchOrientation && targetOrientation === "portrait")
            return true
        return false
    }

    function activateForOutput(outputName) {
        const chosen = (outputName && outputName.length > 0)
            ? outputName
            : (OutputStage.selectedOutput.length > 0 ? OutputStage.selectedOutput : OutputStage.primaryOutput)
        if (chosen.length > 0) {
            targetOutput = chosen
            OutputStage.selectOutput(chosen)
        }
        const info = chosen.length > 0 ? OutputStage.outputInfo(chosen) : OutputStage.selectedItem
        const desiredMode = (info && info.mode) ? String(info.mode) : DaemonState.mode
        loadMediaMode(desiredMode || "Video")
        if (smartMatchOrientation)
            applySmartOrientation()
        if (!WallpaperModel.metadataAvailable && !WallpaperModel.metadataUnsupported && DaemonState.daemonConnected)
            WallpaperModel.refreshMetadata()
        initialized = true
    }

    function loadMediaMode(mode) {
        const normalized = mode === "Image" ? "Image" : "Video"
        activeMediaMode = normalized
        if (DaemonState.daemonConnected && (WallpaperModel.mode !== normalized || WallpaperModel.count === 0))
            WallpaperModel.load(normalized)
    }

    function applySmartOrientation() {
        if (smartMatchOrientation)
            WallpaperFilterModel.orientationFilter = targetOrientation
    }

    function castWallpaper(outputName, path, filename) {
        const dest = outputName.length > 0 ? outputName : page.targetOutput
        OutputStage.setOutputWallpaper(dest, path)
        if (dest.length > 0)
            toastRequested(qsTr("已将「%1」投送到 %2").arg(displayTitle(filename)).arg(dest), false)
        else
            toastRequested(qsTr("正在应用「%1」").arg(displayTitle(filename)), false)
    }

    function displayTitle(filename) {
        if (!filename || !filename.length)
            return ""
        const dot = filename.lastIndexOf(".")
        return dot > 0 ? filename.slice(0, dot) : filename
    }

    function shortResolution(w, h) {
        if (w <= 0 || h <= 0)
            return ""
        const longEdge = Math.max(w, h)
        if (longEdge >= 3800) return "4K"
        if (longEdge >= 2500) return "2K"
        if (longEdge >= 1900) return "1080p"
        return w + "×" + h
    }

    onTargetOutputChanged: {
        if (smartMatchOrientation)
            applySmartOrientation()
    }

    Connections {
        target: OutputStage
        function onSelectedOutputChanged() {
            if (page.targetOutput.length === 0 || OutputStage.outputNames().indexOf(page.targetOutput) < 0)
                page.targetOutput = OutputStage.selectedOutput
        }
        function onCountChanged() {
            if (page.targetOutput.length === 0 || OutputStage.outputNames().indexOf(page.targetOutput) < 0)
                page.targetOutput = OutputStage.selectedOutput
        }
    }

    Connections {
        target: DaemonState
        function onDaemonConnectedChanged() {
            if (DaemonState.daemonConnected && page.visible)
                page.activateForOutput(page.targetOutput)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.topMargin: 16
        anchors.bottomMargin: 14
        spacing: 12

        // 顶部第一行：目标屏幕胶囊 + 搜索 + 排序 + 重扫
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            // 目标投送屏幕选择器胶囊
            Button {
                id: targetOutputBtn
                implicitHeight: 36
                implicitWidth: targetBtnRow.implicitWidth + 24
                hoverEnabled: true
                enabled: OutputStage.count > 0

                background: Rectangle {
                    radius: 18
                    color: targetOutputPopup.visible ? App.Theme.accentContainer : (targetOutputBtn.hovered ? App.Theme.cardHover : App.Theme.surface)
                    border.color: targetOutputPopup.visible ? App.Theme.accent : App.Theme.border
                    border.width: 1
                }

                contentItem: RowLayout {
                    id: targetBtnRow
                    spacing: 7
                    UiIcon {
                        name: page.targetOrientation === "portrait" ? "portrait" : "monitor"
                        color: App.Theme.accent
                        Layout.preferredWidth: 15
                        Layout.preferredHeight: 15
                    }
                    Text {
                        text: qsTr("投送到")
                        textFormat: Text.PlainText
                        color: App.Theme.textSecondary
                        font.pixelSize: 11
                    }
                    Text {
                        text: page.targetOutput.length > 0 ? page.targetOutput : qsTr("主屏")
                        textFormat: Text.PlainText
                        color: App.Theme.text
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Text {
                        visible: OutputStage.count > 0
                        text: page.targetOrientation === "portrait" ? qsTr("竖屏") : qsTr("横屏")
                        textFormat: Text.PlainText
                        color: App.Theme.accent
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                    UiIcon {
                        visible: OutputStage.count > 1
                        name: "chevron"
                        color: App.Theme.textSecondary
                        rotation: 90
                        Layout.preferredWidth: 12
                        Layout.preferredHeight: 12
                    }
                }

                onClicked: {
                    if (OutputStage.count > 1)
                        targetOutputPopup.visible ? targetOutputPopup.close() : targetOutputPopup.open()
                }
            }

            // 搜索框
            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: 180
                Layout.maximumWidth: 420
                height: 36
                radius: 18
                color: App.Theme.surface
                border.color: searchInput.activeFocus ? App.Theme.accent : App.Theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 8

                    UiIcon {
                        name: "search"
                        color: App.Theme.textSecondary
                        Layout.preferredWidth: 15
                        Layout.preferredHeight: 15
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        color: App.Theme.text
                        font.pixelSize: 12
                        selectByMouse: true
                        clip: true
                        text: WallpaperFilterModel.searchText
                        onTextChanged: WallpaperFilterModel.searchText = text

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: qsTr("搜索壁纸名称…")
                            textFormat: Text.PlainText
                            color: App.Theme.textDisabled
                            font.pixelSize: 12
                            visible: searchInput.text.length === 0
                        }
                    }

                    UiButton {
                        visible: searchInput.text.length > 0
                        iconName: "close"
                        kind: "flat"
                        implicitWidth: 24
                        implicitHeight: 24
                        iconSize: 12
                        onClicked: {
                            searchInput.text = ""
                            WallpaperFilterModel.searchText = ""
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // 排序选择
            UiComboBox {
                id: sortCombo
                implicitWidth: 132
                implicitHeight: 36
                readonly property var sortKeys: WallpaperModel.metadataAvailable
                    ? ["name", "modified", "added", "recent", "count", "duration"]
                    : ["name", "modified"]
                model: WallpaperModel.metadataAvailable
                    ? [qsTr("按名称"), qsTr("最近修改"), qsTr("最近添加"), qsTr("最近播放"), qsTr("播放最多"), qsTr("展示最久")]
                    : [qsTr("按名称"), qsTr("最近修改")]
                currentIndex: Math.max(0, sortKeys.indexOf(WallpaperFilterModel.sortKey))
                onActivated: WallpaperFilterModel.sortKey = sortKeys[index]
            }

            UiButton {
                iconName: "refresh"
                kind: "outline"
                implicitWidth: 36
                implicitHeight: 36
                enabled: DaemonState.daemonConnected && !WallpaperModel.loading
                hint: qsTr("重新扫描壁纸目录")
                onClicked: {
                    LianwallApp.daemonRescan()
                    WallpaperModel.load(page.activeMediaMode)
                    if (WallpaperModel.metadataAvailable)
                        WallpaperModel.refreshMetadata()
                }
            }
        }

        // 第二行：轻量筛选胶囊（媒体类型 · 方向适配 · 收藏/排除）
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // 视频 / 图片 媒体切换
            Rectangle {
                height: 30
                implicitWidth: mediaSwitchRow.implicitWidth + 6
                radius: 15
                color: App.Theme.pillBg

                RowLayout {
                    id: mediaSwitchRow
                    anchors.centerIn: parent
                    spacing: 2

                    Button {
                        implicitHeight: 24
                        implicitWidth: mvRow.implicitWidth + 16
                        hoverEnabled: true
                        background: Rectangle {
                            radius: 12
                            color: page.activeMediaMode === "Video" ? App.Theme.surfaceElevated : "transparent"
                            border.color: page.activeMediaMode === "Video" ? App.Theme.border : "transparent"
                        }
                        contentItem: RowLayout {
                            id: mvRow
                            spacing: 4
                            UiIcon { name: "video"; color: page.activeMediaMode === "Video" ? App.Theme.accent : App.Theme.textSecondary; Layout.preferredWidth: 12; Layout.preferredHeight: 12 }
                            Text {
                                text: qsTr("视频")
                                textFormat: Text.PlainText
                                color: page.activeMediaMode === "Video" ? App.Theme.text : App.Theme.textSecondary
                                font.pixelSize: 11
                                font.weight: page.activeMediaMode === "Video" ? Font.Medium : Font.Normal
                            }
                        }
                        onClicked: page.loadMediaMode("Video")
                    }

                    Button {
                        implicitHeight: 24
                        implicitWidth: miRow.implicitWidth + 16
                        hoverEnabled: true
                        background: Rectangle {
                            radius: 12
                            color: page.activeMediaMode === "Image" ? App.Theme.surfaceElevated : "transparent"
                            border.color: page.activeMediaMode === "Image" ? App.Theme.border : "transparent"
                        }
                        contentItem: RowLayout {
                            id: miRow
                            spacing: 4
                            UiIcon { name: "image"; color: page.activeMediaMode === "Image" ? App.Theme.accent : App.Theme.textSecondary; Layout.preferredWidth: 12; Layout.preferredHeight: 12 }
                            Text {
                                text: qsTr("图片")
                                textFormat: Text.PlainText
                                color: page.activeMediaMode === "Image" ? App.Theme.text : App.Theme.textSecondary
                                font.pixelSize: 11
                                font.weight: page.activeMediaMode === "Image" ? Font.Medium : Font.Normal
                            }
                        }
                        onClicked: page.loadMediaMode("Image")
                    }
                }
            }

            Rectangle { width: 1; height: 16; color: App.Theme.border }

            // 方向筛选胶囊
            UiButton {
                text: qsTr("适配当前屏")
                iconName: "sparkle"
                iconSize: 13
                implicitHeight: 30
                kind: page.smartMatchOrientation ? "tonal" : "outline"
                selected: page.smartMatchOrientation
                onClicked: {
                    page.smartMatchOrientation = !page.smartMatchOrientation
                    WallpaperFilterModel.orientationFilter = page.smartMatchOrientation ? page.targetOrientation : ""
                }
            }

            UiButton {
                text: qsTr("横屏")
                implicitHeight: 30
                kind: (!page.smartMatchOrientation && WallpaperFilterModel.orientationFilter === "landscape") ? "tonal" : "flat"
                selected: !page.smartMatchOrientation && WallpaperFilterModel.orientationFilter === "landscape"
                onClicked: {
                    page.smartMatchOrientation = false
                    WallpaperFilterModel.orientationFilter = WallpaperFilterModel.orientationFilter === "landscape" ? "" : "landscape"
                }
            }

            UiButton {
                text: qsTr("竖屏")
                implicitHeight: 30
                kind: (!page.smartMatchOrientation && WallpaperFilterModel.orientationFilter === "portrait") ? "tonal" : "flat"
                selected: !page.smartMatchOrientation && WallpaperFilterModel.orientationFilter === "portrait"
                onClicked: {
                    page.smartMatchOrientation = false
                    WallpaperFilterModel.orientationFilter = WallpaperFilterModel.orientationFilter === "portrait" ? "" : "portrait"
                }
            }

            Rectangle { width: 1; height: 16; color: App.Theme.border }

            // 收藏筛选
            UiButton {
                visible: WallpaperModel.metadataAvailable
                iconName: "heart"
                iconFilled: WallpaperFilterModel.favoritesOnly
                iconSize: 13
                text: qsTr("仅收藏")
                implicitHeight: 30
                kind: WallpaperFilterModel.favoritesOnly ? "tonal" : "flat"
                selected: WallpaperFilterModel.favoritesOnly
                onClicked: WallpaperFilterModel.favoritesOnly = !WallpaperFilterModel.favoritesOnly
            }

            // 已排除轮换筛选
            UiButton {
                iconName: "lock"
                iconSize: 13
                text: qsTr("已排除")
                implicitHeight: 30
                kind: WallpaperFilterModel.lockFilter === 1 ? "tonal" : "flat"
                selected: WallpaperFilterModel.lockFilter === 1
                onClicked: WallpaperFilterModel.lockFilter = WallpaperFilterModel.lockFilter === 1 ? -1 : 1
            }

            Item { Layout.fillWidth: true }

            Text {
                text: qsTr("显示 %1 / %2").arg(WallpaperFilterModel.count).arg(WallpaperModel.count)
                textFormat: Text.PlainText
                color: App.Theme.textSecondary
                font.pixelSize: 11
            }
        }

        // 主体：无框壁纸网格 + 右侧滑出详情抽屉
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: inspectorDrawer.open ? 14 : 0

            // 壁纸网格容器
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                GridView {
                    id: galleryGrid
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: WallpaperFilterModel
                    cacheBuffer: 420
                    ScrollBar.vertical: StyledScrollBar {}

                    readonly property int spacing: 14
                    readonly property int minCardW: page.portraitGridMode ? 172 : 228
                    readonly property int columns: Math.max(2, Math.floor((width + spacing) / (minCardW + spacing)))
                    cellWidth: Math.floor((width - 4) / columns)
                    cellHeight: Math.round((cellWidth - spacing) * (page.portraitGridMode ? 1.32 : 0.63)) + 36

                    delegate: Item {
                        id: cardCell
                        required property int index
                        required property var model

                        readonly property string path: model.wallpaperPath
                        readonly property string filename: model.wallpaperFilename
                        readonly property bool isVideo: model.wallpaperIsVideo
                        readonly property bool isLocked: model.wallpaperLocked
                        readonly property bool isFavorite: model.wallpaperFavorite
                        readonly property int imgW: model.wallpaperWidth
                        readonly property int imgH: model.wallpaperHeight
                        readonly property var activeOutputs: model.wallpaperActiveOutputs || []
                        readonly property bool isInspected: page.inspectedPath === path
                        readonly property bool isActiveOnTarget: activeOutputs.indexOf(page.targetOutput) >= 0
                        readonly property bool cardHovered: cardMouse.containsMouse || castPillBtn.hovered || moreCastBtn.hovered || favBtn.hovered

                        width: galleryGrid.cellWidth
                        height: galleryGrid.cellHeight

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.rightMargin: galleryGrid.spacing
                            anchors.bottomMargin: 12
                            spacing: 6

                            // 无框圆角缩略图卡片
                            Rectangle {
                                id: thumbFrame
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 12
                                color: App.Theme.stageSurface
                                border.width: cardCell.isInspected || cardCell.isActiveOnTarget ? 2 : 1
                                border.color: cardCell.isInspected
                                    ? App.Theme.accent
                                    : cardCell.isActiveOnTarget
                                        ? App.Theme.accent
                                        : cardCell.cardHovered
                                            ? App.Theme.borderStrong
                                            : App.Theme.borderSubtle
                                clip: true

                                Image {
                                    id: thumbImg
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    asynchronous: true
                                    cache: true
                                    smooth: true
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: page.portraitGridMode ? 280 : 380
                                    sourceSize.height: page.portraitGridMode ? 380 : 250
                                    source: "image://thumbnail/" + encodeURIComponent(cardCell.path) + "?t=" + WallpaperModel.refreshToken
                                    opacity: status === Image.Ready ? (cardCell.isLocked ? 0.6 : 1.0) : 0.0
                                    Behavior on opacity { NumberAnimation { duration: 180 } }
                                }

                                // 加载占位
                                UiIcon {
                                    visible: thumbImg.status !== Image.Ready
                                    anchors.centerIn: parent
                                    name: cardCell.isVideo ? "video" : "image"
                                    color: App.Theme.textDisabled
                                    width: 24
                                    height: 24
                                }

                                // 左上角：正在哪些屏幕上显示的归属徽标
                                Row {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.margins: 8
                                    spacing: 4
                                    visible: cardCell.activeOutputs.length > 0

                                    Repeater {
                                        model: cardCell.activeOutputs
                                        delegate: Rectangle {
                                            required property string modelData
                                            height: 20
                                            width: outBadgeTxt.implicitWidth + 12
                                            radius: 10
                                            color: App.Theme.accent
                                            Text {
                                                id: outBadgeTxt
                                                anchors.centerIn: parent
                                                text: modelData
                                                textFormat: Text.PlainText
                                                color: App.Theme.textOnAccent
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }
                                }

                                // 右上角：收藏/锁定静默小标
                                Row {
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 8
                                    spacing: 4

                                    Rectangle {
                                        visible: cardCell.isLocked
                                        width: 22
                                        height: 22
                                        radius: 11
                                        color: App.Theme.glassBg
                                        UiIcon {
                                            anchors.centerIn: parent
                                            name: "lock"
                                            color: App.Theme.warning
                                            width: 11
                                            height: 11
                                        }
                                    }

                                    Rectangle {
                                        visible: cardCell.isFavorite && !cardCell.cardHovered
                                        width: 22
                                        height: 22
                                        radius: 11
                                        color: App.Theme.glassBg
                                        UiIcon {
                                            anchors.centerIn: parent
                                            name: "heart"
                                            filled: true
                                            color: App.Theme.mtfPink
                                            width: 11
                                            height: 11
                                        }
                                    }
                                }

                                // 卡片点击区域（单击打开详情抽屉，双击立即投送）
                                MouseArea {
                                    id: cardMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.inspectedPath = (page.inspectedPath === cardCell.path) ? "" : cardCell.path
                                    onDoubleClicked: page.castWallpaper(page.targetOutput, cardCell.path, cardCell.filename)
                                }

                                // 悬停浮现毛玻璃快捷投送条
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 44
                                    opacity: cardCell.cardHovered ? 1.0 : 0.0
                                    visible: opacity > 0.02
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: "#000A0910" }
                                        GradientStop { position: 1.0; color: "#D60A0910" }
                                    }
                                    Behavior on opacity { NumberAnimation { duration: 130 } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        anchors.bottomMargin: 6
                                        spacing: 5

                                        // 主投送按钮
                                        Button {
                                            id: castPillBtn
                                            Layout.fillWidth: true
                                            implicitHeight: 28
                                            hoverEnabled: true
                                            enabled: DaemonState.daemonConnected
                                            background: Rectangle {
                                                radius: 8
                                                color: castPillBtn.hovered ? App.Theme.accentHover : App.Theme.accent
                                            }
                                            contentItem: Text {
                                                text: page.targetOutput.length > 0
                                                    ? qsTr("投到 %1").arg(page.targetOutput)
                                                    : qsTr("设为壁纸")
                                                textFormat: Text.PlainText
                                                color: App.Theme.textOnAccent
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                elide: Text.ElideRight
                                            }
                                            onClicked: page.castWallpaper(page.targetOutput, cardCell.path, cardCell.filename)
                                        }

                                        // 多屏快速选屏下拉箭头
                                        Button {
                                            id: moreCastBtn
                                            visible: OutputStage.multiOutputCapable && OutputStage.count > 1
                                            implicitWidth: 28
                                            implicitHeight: 28
                                            hoverEnabled: true
                                            enabled: DaemonState.daemonConnected
                                            background: Rectangle {
                                                radius: 8
                                                color: moreCastBtn.hovered ? "#E62A2538" : App.Theme.glassBg
                                                border.color: App.Theme.glassBorder
                                            }
                                            contentItem: UiIcon {
                                                name: "chevron"
                                                color: "#FFFFFF"
                                                rotation: 90
                                                anchors.centerIn: parent
                                                width: 12
                                                height: 12
                                            }
                                            onClicked: {
                                                quickCastMenu.targetPath = cardCell.path
                                                quickCastMenu.targetFilename = cardCell.filename
                                                const pos = moreCastBtn.mapToItem(page, 0, moreCastBtn.height + 4)
                                                quickCastMenu.x = Math.min(page.width - quickCastMenu.width - 12, Math.max(12, pos.x - quickCastMenu.width + moreCastBtn.width))
                                                quickCastMenu.y = Math.min(page.height - quickCastMenu.height - 12, pos.y)
                                                quickCastMenu.open()
                                            }
                                        }

                                        // 悬停收藏按钮
                                        Button {
                                            id: favBtn
                                            visible: WallpaperModel.metadataAvailable
                                            implicitWidth: 28
                                            implicitHeight: 28
                                            hoverEnabled: true
                                            enabled: DaemonState.daemonConnected
                                                && WallpaperModel.pendingFavorites.indexOf(cardCell.path) < 0
                                            background: Rectangle {
                                                radius: 8
                                                color: favBtn.hovered ? "#E62A2538" : App.Theme.glassBg
                                                border.color: App.Theme.glassBorder
                                            }
                                            contentItem: UiIcon {
                                                name: "heart"
                                                filled: cardCell.isFavorite
                                                color: cardCell.isFavorite ? App.Theme.mtfPink : "#FFFFFF"
                                                anchors.centerIn: parent
                                                width: 13
                                                height: 13
                                            }
                                            onClicked: WallpaperModel.setFavorite(cardCell.path, !cardCell.isFavorite)
                                        }
                                    }
                                }
                            }

                            // 极简底部标题与清晰度标识
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 2
                                Layout.rightMargin: 2
                                spacing: 6

                                Text {
                                    text: page.displayTitle(cardCell.filename)
                                    textFormat: Text.PlainText
                                    color: cardCell.isInspected ? App.Theme.accent : App.Theme.text
                                    font.pixelSize: 12
                                    font.weight: cardCell.isInspected ? Font.Medium : Font.Normal
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    readonly property string resTag: page.shortResolution(cardCell.imgW, cardCell.imgH)
                                    visible: resTag.length > 0
                                    text: resTag
                                    textFormat: Text.PlainText
                                    color: App.Theme.textSecondary
                                    font.pixelSize: 10
                                }
                            }
                        }
                    }
                }

                // 加载中或空状态提示
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10
                    visible: WallpaperModel.loading || WallpaperFilterModel.count === 0

                    BusyIndicator {
                        visible: WallpaperModel.loading
                        running: visible
                        Layout.alignment: Qt.AlignHCenter
                    }

                    UiIcon {
                        visible: !WallpaperModel.loading
                        name: "grid"
                        color: App.Theme.textDisabled
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                    }

                    Text {
                        text: WallpaperModel.loading
                            ? qsTr("正在加载壁纸库…")
                            : (WallpaperModel.count === 0 ? qsTr("当前模式目录下没有壁纸") : qsTr("没有符合筛选条件的壁纸"))
                        textFormat: Text.PlainText
                        color: App.Theme.text
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        Layout.alignment: Qt.AlignHCenter
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8
                        visible: !WallpaperModel.loading

                        UiButton {
                            visible: WallpaperModel.count > 0
                            text: qsTr("清除筛选")
                            kind: "tonal"
                            onClicked: {
                                searchInput.text = ""
                                WallpaperFilterModel.searchText = ""
                                WallpaperFilterModel.orientationFilter = ""
                                WallpaperFilterModel.favoritesOnly = false
                                WallpaperFilterModel.lockFilter = -1
                                page.smartMatchOrientation = false
                            }
                        }

                        UiButton {
                            visible: WallpaperModel.count === 0
                            text: qsTr("打开壁纸目录")
                            iconName: "folder"
                            kind: "outline"
                            onClicked: ConfigManager.openDirectory(
                                page.activeMediaMode === "Image" ? ConfigManager.imageDir : ConfigManager.videoDir)
                        }
                    }
                }
            }

            // 右侧滑入壁纸详情抽屉
            GalleryInspectorDrawer {
                id: inspectorDrawer
                open: page.inspectedPath.length > 0
                wallpaperPath: page.inspectedPath
                targetOutput: page.targetOutput
                thumbnailToken: WallpaperModel.refreshToken
                Layout.fillHeight: true
                Layout.preferredWidth: open ? 336 : 0
                visible: Layout.preferredWidth > 4

                Behavior on Layout.preferredWidth {
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }

                onCloseRequested: page.inspectedPath = ""
                onCastToOutput: function(outputName, path) {
                    const info = WallpaperModel.itemInfoByPath(path)
                    page.castWallpaper(outputName, path, String(info.filename || ""))
                }
                onCopiedToast: function(text) { page.toastRequested(text, false) }
            }
        }
    }

    // 目标屏幕切换弹层
    Popup {
        id: targetOutputPopup
        width: 236
        padding: 8
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        onAboutToShow: {
            const p = targetOutputBtn.mapToItem(page, 0, targetOutputBtn.height + 6)
            x = Math.max(12, Math.min(page.width - width - 12, p.x))
            y = p.y
        }

        background: Rectangle {
            radius: 14
            color: App.Theme.surfaceElevated
            border.color: App.Theme.border
            border.width: 1
        }

        contentItem: ColumnLayout {
            spacing: 4
            Repeater {
                model: OutputStage
                delegate: Button {
                    required property string outputName
                    required property string outputOrientation
                    required property int outputWidth
                    required property int outputHeight
                    required property bool outputIsPrimary
                    readonly property bool selected: page.targetOutput === outputName

                    Layout.fillWidth: true
                    implicitHeight: 38
                    hoverEnabled: true
                    background: Rectangle {
                        radius: 9
                        color: selected ? App.Theme.accentContainer : parent.hovered ? App.Theme.cardHover : "transparent"
                    }
                    contentItem: RowLayout {
                        spacing: 8
                        UiIcon {
                            name: outputOrientation === "portrait" ? "portrait" : "monitor"
                            color: selected ? App.Theme.accent : App.Theme.textSecondary
                            Layout.preferredWidth: 15
                            Layout.preferredHeight: 15
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: outputName + (outputIsPrimary ? (" · " + qsTr("主屏")) : "")
                                textFormat: Text.PlainText
                                color: selected ? App.Theme.accent : App.Theme.text
                                font.pixelSize: 12
                                font.weight: selected ? Font.DemiBold : Font.Normal
                            }
                            Text {
                                text: outputWidth + "×" + outputHeight + " · "
                                    + (outputOrientation === "portrait" ? qsTr("竖屏") : qsTr("横屏"))
                                textFormat: Text.PlainText
                                color: App.Theme.textSecondary
                                font.pixelSize: 10
                            }
                        }
                        UiIcon {
                            visible: selected
                            name: "check"
                            color: App.Theme.accent
                            Layout.preferredWidth: 13
                            Layout.preferredHeight: 13
                        }
                    }
                    onClicked: {
                        page.targetOutput = outputName
                        OutputStage.selectOutput(outputName)
                        targetOutputPopup.close()
                    }
                }
            }
        }
    }

    // 悬停快捷投送至任意屏幕的浮窗菜单
    Popup {
        id: quickCastMenu
        property string targetPath: ""
        property string targetFilename: ""
        width: 210
        padding: 8
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: 14
            color: App.Theme.surfaceElevated
            border.color: App.Theme.border
            border.width: 1
        }

        contentItem: ColumnLayout {
            spacing: 4
            Text {
                text: qsTr("选择投送屏幕")
                textFormat: Text.PlainText
                color: App.Theme.textSecondary
                font.pixelSize: 10
                font.weight: Font.Medium
                Layout.leftMargin: 6
                Layout.bottomMargin: 2
            }
            Repeater {
                model: OutputStage
                delegate: Button {
                    required property string outputName
                    required property string outputOrientation
                    Layout.fillWidth: true
                    implicitHeight: 32
                    hoverEnabled: true
                    background: Rectangle {
                        radius: 8
                        color: parent.hovered ? App.Theme.cardHover : "transparent"
                    }
                    contentItem: RowLayout {
                        spacing: 8
                        UiIcon {
                            name: outputOrientation === "portrait" ? "portrait" : "monitor"
                            color: App.Theme.accent
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14
                        }
                        Text {
                            text: outputName
                            textFormat: Text.PlainText
                            color: App.Theme.text
                            font.pixelSize: 12
                            Layout.fillWidth: true
                        }
                        Text {
                            text: outputOrientation === "portrait" ? qsTr("竖屏") : qsTr("横屏")
                            textFormat: Text.PlainText
                            color: App.Theme.textSecondary
                            font.pixelSize: 10
                        }
                    }
                    onClicked: {
                        page.castWallpaper(outputName, quickCastMenu.targetPath, quickCastMenu.targetFilename)
                        quickCastMenu.close()
                    }
                }
            }
        }
    }
}
