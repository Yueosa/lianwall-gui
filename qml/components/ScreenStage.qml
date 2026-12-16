import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import ".." as App

/// 多屏可视化拓扑画布：按 Wayland 逻辑坐标等比归一化排布所有显示器
Rectangle {
    id: stage

    property var model: OutputStage
    property string selectedOutput: OutputStage.selectedOutput
    property int thumbnailToken: WallpaperModel.refreshToken

    signal outputSelected(string outputName)
    signal openGalleryForOutput(string outputName)

    radius: App.Theme.radiusXl
    color: App.Theme.stageSurface
    border.color: App.Theme.borderSubtle
    border.width: 1
    clip: true

    readonly property int padX: 30
    readonly property int padY: 26
    readonly property int gapPx: 14

    // 计算所有屏幕的归一化几何布局
    function computeLayout() {
        const count = model ? model.count : 0
        if (count <= 0 || width <= 2 * padX || height <= 2 * padY)
            return []

        const items = []
        let allHavePos = true
        for (let i = 0; i < count; ++i) {
            const name = model.outputNames()[i]
            const info = model.outputInfo(name)
            const w = Math.max(100, Number(info.width) || 1920)
            const h = Math.max(100, Number(info.height) || 1080)
            const hasPos = Boolean(info.hasPosition)
            if (!hasPos)
                allHavePos = false
            items.push({
                name: name,
                x: Number(info.x) || 0,
                y: Number(info.y) || 0,
                w: w,
                h: h,
                hasPos: hasPos
            })
        }

        const availW = Math.max(160, width - 2 * padX)
        const availH = Math.max(140, height - 2 * padY)
        const rects = []

        if (allHavePos && count > 1) {
            let minX = items[0].x
            let minY = items[0].y
            let maxX = items[0].x + items[0].w
            let maxY = items[0].y + items[0].h
            for (let i = 1; i < items.length; ++i) {
                minX = Math.min(minX, items[i].x)
                minY = Math.min(minY, items[i].y)
                maxX = Math.max(maxX, items[i].x + items[i].w)
                maxY = Math.max(maxY, items[i].y + items[i].h)
            }
            const spanW = Math.max(1, maxX - minX)
            const spanH = Math.max(1, maxY - minY)
            const scale = Math.min(availW / spanW, availH / spanH)
            const usedW = spanW * scale
            const usedH = spanH * scale
            const originX = (width - usedW) / 2
            const originY = (height - usedH) / 2

            for (let i = 0; i < items.length; ++i) {
                const inset = 5
                const rx = originX + (items[i].x - minX) * scale + inset
                const ry = originY + (items[i].y - minY) * scale + inset
                const rw = Math.max(108, items[i].w * scale - inset * 2)
                const rh = Math.max(92, items[i].h * scale - inset * 2)
                rects.push({ x: rx, y: ry, w: rw, h: rh })
            }
            return rects
        }

        // 单屏或无坐标回退：居中按真实宽高比横排
        const maxSingleW = count === 1 ? Math.min(availW * 0.78, 660) : availW
        const maxSingleH = count === 1 ? Math.min(availH * 0.88, 390) : availH
        const totalRatio = items.reduce(function(acc, it) { return acc + (it.w / it.h) }, 0)
        const totalGap = gapPx * Math.max(0, count - 1)
        const baseH = Math.min(maxSingleH, (maxSingleW - totalGap) / Math.max(0.5, totalRatio))
        const totalW = totalRatio * baseH + totalGap
        let cursorX = (width - totalW) / 2

        for (let i = 0; i < items.length; ++i) {
            const rw = Math.max(112, (items[i].w / items[i].h) * baseH)
            const rh = Math.max(96, baseH)
            const ry = (height - rh) / 2
            rects.push({ x: cursorX, y: ry, w: rw, h: rh })
            cursorX += rw + gapPx
        }
        return rects
    }

    property var layoutRects: []
    function refreshLayout() {
        layoutRects = computeLayout()
    }

    onWidthChanged: refreshLayout()
    onHeightChanged: refreshLayout()
    Component.onCompleted: refreshLayout()

    Connections {
        target: OutputStage
        function onCountChanged() { stage.refreshLayout() }
        function onModelReset() { stage.refreshLayout() }
        function onBackendModeChanged() { stage.refreshLayout() }
    }

    // 极轻环境氛围光晕（仅在硬件加速时启用高斯模糊，软件渲染回退为柔和渐变）
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        opacity: App.Theme.isDark ? 0.24 : 0.16
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: App.Theme.accentContainer }
            GradientStop { position: 0.5; color: "transparent" }
            GradientStop { position: 1.0; color: App.Theme.accentContainer }
        }
    }

    Loader {
        anchors.fill: parent
        active: GraphicsInfo.api !== GraphicsInfo.Software
            && GraphicsInfo.api !== GraphicsInfo.Unknown
            && String(OutputStage.selectedItem.currentPath || "").length > 0
        sourceComponent: Item {
            anchors.fill: parent
            Image {
                id: auraSource
                anchors.fill: parent
                visible: false
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 160
                sourceSize.height: 90
                source: "image://thumbnail/" + encodeURIComponent(String(OutputStage.selectedItem.currentPath || "")) + "?t=" + stage.thumbnailToken
            }
            MultiEffect {
                anchors.fill: parent
                source: auraSource
                blurEnabled: true
                blur: 0.9
                blurMax: 48
                opacity: App.Theme.isDark ? 0.16 : 0.10
            }
        }
    }

    // 多屏物理轮廓渲染
    Repeater {
        model: stage.model
        delegate: MonitorSilhouette {
            required property int index
            required property var model

            readonly property var box: index < stage.layoutRects.length
                ? stage.layoutRects[index]
                : { x: 40, y: 40, w: 320, h: 180 }

            x: box.x
            y: box.y
            width: box.w
            height: box.h
            z: selected ? 5 : (hovered ? 3 : 1)

            outputName: model.outputName
            outputDescription: model.outputDescription
            outputWidth: model.outputWidth
            outputHeight: model.outputHeight
            outputPhysicalWidth: model.outputPhysicalWidth
            outputPhysicalHeight: model.outputPhysicalHeight
            outputRefreshHz: model.outputRefreshHz
            outputOrientation: model.outputOrientation
            outputIsPrimary: model.outputIsPrimary
            outputMode: model.outputMode
            outputCurrentPath: model.outputCurrentPath
            outputCurrentTitle: model.outputCurrentTitle
            outputPhase: model.outputPhase
            outputPaused: model.outputPaused
            outputNextSwitchSecs: model.outputNextSwitchSecs
            outputVramDegraded: model.outputVramDegraded
            outputLastError: model.outputLastError
            outputBusy: model.outputBusy
            outputEffectiveFit: model.outputEffectiveFit

            selected: stage.selectedOutput === model.outputName
            thumbnailToken: stage.thumbnailToken

            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            onSelectedClicked: stage.outputSelected(model.outputName)
            onDoubleClicked: {
                stage.outputSelected(model.outputName)
                stage.openGalleryForOutput(model.outputName)
            }
            onPrevRequested: OutputStage.prevOutput(model.outputName)
            onNextRequested: OutputStage.nextOutput(model.outputName)
        }
    }

    // 发现显示器中 / 无输出空态
    ColumnLayout {
        anchors.centerIn: parent
        spacing: 10
        visible: OutputStage.count === 0

        UiIcon {
            name: "monitor"
            color: App.Theme.textSecondary
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
        }
        Text {
            text: OutputStage.loading ? qsTr("正在检测显示器拓扑…") : qsTr("未检测到可用显示器")
            textFormat: Text.PlainText
            color: App.Theme.text
            font.pixelSize: 14
            font.weight: Font.Medium
            Layout.alignment: Qt.AlignHCenter
        }
        Text {
            visible: OutputStage.error.length > 0
            text: OutputStage.error
            textFormat: Text.PlainText
            color: App.Theme.textSecondary
            font.pixelSize: 11
            Layout.alignment: Qt.AlignHCenter
        }
        UiButton {
            text: qsTr("重新检测")
            iconName: "refresh"
            kind: "tonal"
            Layout.alignment: Qt.AlignHCenter
            onClicked: OutputStage.refresh()
        }
    }

    // 右下角极轻交互提示（仅多屏时显示）
    Text {
        visible: OutputStage.count > 1
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 12
        text: qsTr("单击选择控制屏幕 · 双击进入画廊选壁纸")
        textFormat: Text.PlainText
        color: App.Theme.textSecondary
        opacity: 0.72
        font.pixelSize: 10
    }
}
