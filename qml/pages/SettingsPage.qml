import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".." as App
import "../components" as C

/// 设置中心（Settings）：五分区左侧导航 + 居中阅读区 + 渐进式披露高级选项
Item {
    id: root

    property int section: 0
    property bool engineVideoTab: true
    property string selectedLogLevel: ""

    signal toastRequested(string message, bool isError)

    readonly property string engineSection: engineVideoTab ? "video_engine" : "image_engine"
    readonly property string currentBackend: {
        ConfigManager.document
        return String(ConfigManager.value(engineSection + ".backend", engineVideoTab ? "native" : "native"))
    }

    function capability(id) {
        const entries = Frontend.engineInfo.backends || []
        for (let i = 0; i < entries.length; ++i) {
            if (entries[i].id === id)
                return entries[i]
        }
        return null
    }

    function unavailableLabel(id) {
        const entry = capability(id)
        return entry && entry.availability_basis === "not_compiled"
            ? qsTr("此构建未包含原生内置引擎")
            : qsTr("未检测到可执行程序，请安装对应工具或切换原生引擎")
    }

    function hookScopeLabel(hook) {
        const outputs = hook.output
        if (!outputs || outputs.length === 0)
            return qsTr("仅主屏")
        if (outputs.indexOf("*") >= 0)
            return qsTr("全部屏幕")
        return outputs.join(", ")
    }

    function formatUptime(secs) {
        if (secs <= 0)
            return "—"
        const d = Math.floor(secs / 86400)
        const h = Math.floor((secs % 86400) / 3600)
        const m = Math.floor((secs % 3600) / 60)
        if (d > 0)
            return qsTr("%1 天 %2 小时").arg(d).arg(h)
        if (h > 0)
            return qsTr("%1 小时 %2 分钟").arg(h).arg(m)
        return qsTr("%1 分钟").arg(Math.max(1, m))
    }

    onSectionChanged: {
        if (!DaemonState.daemonConnected)
            return
        if (section === 1) {
            Frontend.refreshEngine()
            Frontend.refreshOutputs()
        } else if (section === 3) {
            Frontend.refreshHooks()
        } else if (section === 4) {
            Frontend.refreshEngine()
            Frontend.refreshOutputs()
            Frontend.refreshLogs(selectedLogLevel)
        }
    }

    onVisibleChanged: {
        if (visible && DaemonState.daemonConnected) {
            if (section === 3)
                Frontend.refreshHooks()
            else if (section === 4)
                Frontend.refreshLogs(selectedLogLevel)
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // 左侧分区侧边栏
        Rectangle {
            Layout.preferredWidth: 204
            Layout.fillHeight: true
            color: App.Theme.surface
            border.color: App.Theme.borderSubtle

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 4

                Text {
                    text: qsTr("设置")
                    textFormat: Text.PlainText
                    color: App.Theme.text
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    Layout.leftMargin: 10
                    Layout.topMargin: 4
                    Layout.bottomMargin: 8
                }

                Repeater {
                    model: [
                        { icon: "settings", label: qsTr("常规与目录") },
                        { icon: "monitor", label: qsTr("显示与渲染") },
                        { icon: "shield", label: qsTr("显存保护") },
                        { icon: "automation", label: qsTr("自动化 Hooks") },
                        { icon: "log", label: qsTr("诊断与日志") }
                    ]
                    delegate: Button {
                        id: navItem
                        required property int index
                        required property var modelData
                        readonly property bool active: root.section === index

                        Layout.fillWidth: true
                        implicitHeight: 38
                        hoverEnabled: true

                        background: Rectangle {
                            radius: 10
                            color: navItem.active
                                ? App.Theme.accentContainer
                                : navItem.hovered
                                    ? App.Theme.cardHover
                                    : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }

                        contentItem: RowLayout {
                            spacing: 10
                            C.UiIcon {
                                name: navItem.modelData.icon
                                color: navItem.active ? App.Theme.accent : App.Theme.textSecondary
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                Layout.leftMargin: 4
                            }
                            Text {
                                text: navItem.modelData.label
                                textFormat: Text.PlainText
                                color: navItem.active ? App.Theme.accent : App.Theme.text
                                font.pixelSize: 13
                                font.weight: navItem.active ? Font.Medium : Font.Normal
                                Layout.fillWidth: true
                            }
                        }

                        onClicked: root.section = index
                    }
                }

                Item { Layout.fillHeight: true }

                // 底部保存态与版本信息
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: App.Theme.borderSubtle
                }

                Text {
                    visible: ConfigManager.pendingKeys.length > 0
                    text: qsTr("正在保存更改…")
                    textFormat: Text.PlainText
                    color: App.Theme.accent
                    font.pixelSize: 11
                    Layout.leftMargin: 10
                    Layout.topMargin: 6
                }

                Text {
                    text: "LianWall GUI v" + AppVersion
                    textFormat: Text.PlainText
                    color: App.Theme.textSecondary
                    font.pixelSize: 11
                    Layout.leftMargin: 10
                    Layout.topMargin: 4
                }
            }
        }

        // 右侧居中滚动内容区
        Flickable {
            id: contentFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: contentFrame.implicitHeight + 48
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: C.StyledScrollBar {}

            Item {
                id: contentFrame
                width: Math.min(720, contentFlick.width - 48)
                anchors.horizontalCenter: parent.horizontalCenter
                y: 22
                implicitHeight: sectionsStack.implicitHeight

                ColumnLayout {
                    id: sectionsStack
                    width: parent.width
                    spacing: 16

                    // ========================================================
                    // 分区 0：常规与目录
                    // ========================================================
                    ColumnLayout {
                        visible: root.section === 0
                        Layout.fillWidth: true
                        spacing: 14

                        Text {
                            text: qsTr("常规与目录")
                            textFormat: Text.PlainText
                            color: App.Theme.text
                            font.pixelSize: 18
                            font.weight: Font.DemiBold
                        }

                        // 外观与界面语言（本地偏好，离线也可用）
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 8

                                Text {
                                    text: qsTr("界面外观与语言")
                                    textFormat: Text.PlainText
                                    color: App.Theme.text
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("主题模式")
                                    C.UiButton { text: qsTr("跟随系统"); selected: App.Theme.current === "system"; kind: "flat"; onClicked: ConfigManager.setTheme("system") }
                                    C.UiButton { text: qsTr("浅色"); selected: App.Theme.current === "lian"; kind: "flat"; onClicked: ConfigManager.setTheme("lian") }
                                    C.UiButton { text: qsTr("深色"); selected: App.Theme.current === "lian-dark"; kind: "flat"; onClicked: ConfigManager.setTheme("lian-dark") }
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("强调色")
                                    C.UiButton { text: qsTr("鸢尾"); selected: App.Theme.accentScheme === "iris"; kind: "flat"; onClicked: ConfigManager.setAccentColor("iris") }
                                    C.UiButton { text: qsTr("樱粉"); selected: App.Theme.accentScheme === "pink"; kind: "flat"; onClicked: ConfigManager.setAccentColor("pink") }
                                    C.UiButton { text: qsTr("天空"); selected: App.Theme.accentScheme === "blue"; kind: "flat"; onClicked: ConfigManager.setAccentColor("blue") }
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("界面语言")
                                    divider: false
                                    C.UiComboBox {
                                        implicitWidth: 150
                                        model: ["简体中文", "English"]
                                        currentIndex: ConfigManager.language === "en" ? 1 : 0
                                        onActivated: ConfigManager.setLanguage(index === 1 ? "en" : "zh_CN")
                                    }
                                }
                            }
                        }

                        // 壁纸目录与默认轮换节奏
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 8

                                Text {
                                    text: qsTr("壁纸目录与默认轮换")
                                    textFormat: Text.PlainText
                                    color: App.Theme.text
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("默认启动模式")
                                    description: qsTr("决定守护进程启动时未单独指定模式的屏幕默认播放视频或图片。")
                                    C.ConfigChoice {
                                        settingKey: "paths.mode"
                                        values: ["Video", "Image"]
                                        labels: [qsTr("视频"), qsTr("图片")]
                                        fallbackValue: "Video"
                                    }
                                }

                                C.TextSetting {
                                    Layout.fillWidth: true
                                    title: qsTr("视频壁纸目录")
                                    settingKey: "paths.video_dir"
                                    C.UiButton {
                                        iconName: "folder"
                                        kind: "flat"
                                        hint: qsTr("在文件管理器中打开")
                                        onClicked: ConfigManager.openDirectory(ConfigManager.videoDir)
                                    }
                                }

                                C.TextSetting {
                                    Layout.fillWidth: true
                                    title: qsTr("图片壁纸目录")
                                    settingKey: "paths.image_dir"
                                    C.UiButton {
                                        iconName: "folder"
                                        kind: "flat"
                                        hint: qsTr("在文件管理器中打开")
                                        onClicked: ConfigManager.openDirectory(ConfigManager.imageDir)
                                    }
                                }

                                C.NumberSetting {
                                    Layout.fillWidth: true
                                    title: qsTr("视频默认轮换间隔")
                                    description: qsTr("按 Enter 保存，Esc 取消；填 0 表示关闭自动轮换。单屏间隔可在「桌面」随时独立调整。")
                                    settingKey: "video_engine.interval"
                                    defaultValue: 600
                                    factor: 60
                                    minValue: 10
                                    maxValue: 86400
                                    allowZero: true
                                    unit: qsTr("分钟")
                                }

                                C.NumberSetting {
                                    Layout.fillWidth: true
                                    title: qsTr("图片默认轮换间隔")
                                    settingKey: "image_engine.interval"
                                    defaultValue: 600
                                    factor: 60
                                    minValue: 10
                                    maxValue: 86400
                                    allowZero: true
                                    unit: qsTr("分钟")
                                    divider: false
                                }
                            }
                        }

                        // 本地配置与缓存目录
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 8
                                Text {
                                    text: qsTr("配置与缓存目录")
                                    textFormat: Text.PlainText
                                    color: App.Theme.text
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("配置目录")
                                    description: ConfigManager.configDirPath()
                                    C.UiButton {
                                        text: qsTr("打开目录")
                                        iconName: "folder"
                                        onClicked: ConfigManager.openDirectory(ConfigManager.configDirPath())
                                    }
                                }
                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("缩略图缓存")
                                    description: qsTr("可安全清理并重新生成，不影响收藏记录。")
                                    divider: false
                                    C.UiButton {
                                        text: qsTr("打开目录")
                                        iconName: "folder"
                                        onClicked: ConfigManager.openDirectory(ConfigManager.cacheDirPath())
                                    }
                                }
                            }
                        }

                        // 进阶折叠：轮换选图算法偏好
                        C.CollapsibleSection {
                            Layout.fillWidth: true
                            title: qsTr("进阶：轮换选图偏好")
                            subtitle: qsTr("调整顺时针偏置与随机温度，微调下一张壁纸的抽取分布")
                            expanded: false

                            C.NumberSetting {
                                Layout.fillWidth: true
                                title: qsTr("方向偏置 (bias_lambda)")
                                description: qsTr("数值越高越倾向沿目录顺序前进，0 表示完全无方向偏置。")
                                settingKey: "algorithm.bias_lambda"
                                defaultValue: 0.8
                                minValue: 0
                                maxValue: 4
                                decimals: 2
                            }
                            C.NumberSetting {
                                Layout.fillWidth: true
                                title: qsTr("随机温度 (temperature)")
                                description: qsTr("数值越低越偏向邻近候选，数值越高抽样越随机。")
                                settingKey: "algorithm.temperature"
                                defaultValue: 0.28
                                minValue: 0.01
                                maxValue: 5
                                decimals: 2
                                divider: false
                            }
                        }
                    }

                    // ========================================================
                    // 分区 1：显示与渲染
                    // ========================================================
                    ColumnLayout {
                        visible: root.section === 1
                        Layout.fillWidth: true
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: qsTr("显示与渲染")
                                textFormat: Text.PlainText
                                color: App.Theme.text
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                            }
                            C.UiButton {
                                text: qsTr("刷新探测")
                                iconName: "refresh"
                                enabled: DaemonState.daemonConnected
                                onClicked: {
                                    Frontend.refreshEngine()
                                    Frontend.refreshOutputs()
                                }
                            }
                        }

                        // 多屏主屏配置
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 8

                                Text {
                                    text: qsTr("多屏拓扑")
                                    textFormat: Text.PlainText
                                    color: App.Theme.text
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("默认主显示器")
                                    description: qsTr("用于默认状态摘要、未指定 output 的 Hook 与旧版 CLI 命令。单屏画面适配与解码覆盖可在「桌面」选中屏幕后调整。")
                                    divider: false

                                    C.UiComboBox {
                                        implicitWidth: 196
                                        readonly property var outputVals: {
                                            const arr = [""]
                                            const list = Frontend.outputs || []
                                            for (let i = 0; i < list.length; ++i) {
                                                if (list[i].name)
                                                    arr.push(String(list[i].name))
                                            }
                                            return arr
                                        }
                                        model: {
                                            const labels = [qsTr("自动选择")]
                                            const list = Frontend.outputs || []
                                            for (let i = 0; i < list.length; ++i) {
                                                if (list[i].name)
                                                    labels.push(String(list[i].name))
                                            }
                                            return labels
                                        }
                                        currentIndex: {
                                            const idx = outputVals.indexOf(ConfigManager.multiOutputPrimary)
                                            return idx >= 0 ? idx : 0
                                        }
                                        enabled: DaemonState.daemonConnected
                                        onActivated: OutputStage.setPrimaryOutput(outputVals[index])
                                    }
                                }
                            }
                        }

                        // 渲染后端与全局默认参数
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: qsTr("渲染后端与过渡")
                                        textFormat: Text.PlainText
                                        color: App.Theme.text
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                        Layout.fillWidth: true
                                    }
                                    C.UiButton { text: qsTr("视频引擎"); kind: "flat"; selected: root.engineVideoTab; onClicked: root.engineVideoTab = true }
                                    C.UiButton { text: qsTr("图片引擎"); kind: "flat"; selected: !root.engineVideoTab; onClicked: root.engineVideoTab = false }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10
                                    Repeater {
                                        model: root.engineVideoTab ? ["native", "mpvpaper"] : ["native", "awww"]
                                        C.UiButton {
                                            required property string modelData
                                            readonly property var cap: root.capability(modelData)
                                            readonly property bool available: !cap || cap.available

                                            Layout.fillWidth: true
                                            implicitHeight: 56
                                            iconName: modelData === "native" ? "engine" : "player"
                                            text: (modelData === "native" ? qsTr("LianWall 原生引擎（支持多屏）") : modelData)
                                                + (available ? "" : (" · " + qsTr("不可用")))
                                            selected: root.currentBackend === modelData
                                            enabled: DaemonState.daemonConnected && available
                                            hint: available ? "" : root.unavailableLabel(modelData)
                                            onClicked: ConfigManager.setValue(root.engineSection + ".backend", modelData)
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.Wrap
                                    textFormat: Text.PlainText
                                    font.pixelSize: 11
                                    color: App.Theme.warning
                                    visible: !!root.capability(root.currentBackend) && !root.capability(root.currentBackend).available
                                    text: root.currentBackend + ": " + root.unavailableLabel(root.currentBackend)
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    visible: root.engineVideoTab && root.currentBackend === "native"
                                    title: qsTr("全局视频解码策略")
                                    description: qsTr("优先使用 Vulkan 硬件解码以降低 CPU 占用，不支持的编码将自动回退软件解码。")
                                    C.ConfigChoice {
                                        settingKey: "video_engine.decode"
                                        values: ["auto", "vulkan", "software"]
                                        labels: [qsTr("自动 · 优先硬解"), qsTr("仅 Vulkan 硬解"), qsTr("软件解码")]
                                        fallbackValue: "auto"
                                    }
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    visible: root.currentBackend === "native"
                                    title: qsTr("全局画面适配")
                                    description: qsTr("决定壁纸与屏幕比例不一致时的铺满方式。")
                                    C.ConfigChoice {
                                        settingKey: root.engineSection + ".fit"
                                        values: ["crop", "fit"]
                                        labels: [qsTr("裁剪填满 (crop)"), qsTr("完整适应 (fit)")]
                                        fallbackValue: "crop"
                                    }
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    visible: root.engineVideoTab || root.currentBackend === "native"
                                    title: qsTr("切换过渡效果")
                                    C.ConfigChoice {
                                        settingKey: root.engineSection + ".transition"
                                        values: ["none", "fade"]
                                        labels: [qsTr("直接切换"), qsTr("平滑淡入淡出")]
                                        fallbackValue: root.engineVideoTab ? "none" : "fade"
                                    }
                                }

                                C.NumberSetting {
                                    Layout.fillWidth: true
                                    visible: root.currentBackend === "native"
                                    title: qsTr("过渡时长")
                                    settingKey: root.engineSection + ".transition_ms"
                                    defaultValue: 400
                                    minValue: 0
                                    maxValue: 2000
                                    unit: "ms"
                                }

                                C.NumberSetting {
                                    Layout.fillWidth: true
                                    visible: root.currentBackend === "native"
                                    title: qsTr("过渡动画帧率上限")
                                    description: qsTr("仅限制淡入淡出动画帧率，不影响视频本身播放帧率。")
                                    settingKey: root.engineSection + ".transition_fps"
                                    defaultValue: 60
                                    minValue: 1
                                    maxValue: 120
                                    unit: "fps"
                                    divider: false
                                }

                                C.TextSetting {
                                    Layout.fillWidth: true
                                    visible: root.currentBackend !== "native"
                                    title: root.engineVideoTab ? qsTr("外部输出目标 (display)") : qsTr("外部输出目标 (outputs)")
                                    description: root.engineVideoTab
                                        ? qsTr("* 表示全部输出，或填写单个输出名称。")
                                        : qsTr("留空表示全部输出，也可填写逗号分隔的输出名称。")
                                    settingKey: root.engineVideoTab ? "video_engine.display" : "image_engine.outputs"
                                    divider: false
                                }
                            }
                        }

                        // 外部引擎命令行参数（折叠）
                        C.CollapsibleSection {
                            Layout.fillWidth: true
                            visible: root.currentBackend !== "native"
                            title: qsTr("外部后端命令行参数")
                            subtitle: qsTr("透传给 mpvpaper / mpv / awww 的原始参数列表")
                            expanded: false

                            C.ArgumentsSetting {
                                Layout.fillWidth: true
                                visible: root.engineVideoTab
                                settingKey: "video_engine.mpvpaper_args"
                                title: qsTr("mpvpaper 参数")
                            }
                            C.ArgumentsSetting {
                                Layout.fillWidth: true
                                visible: root.engineVideoTab
                                settingKey: "video_engine.mpv_args"
                                title: qsTr("mpv 参数")
                            }
                            C.TextSetting {
                                Layout.fillWidth: true
                                visible: root.engineVideoTab
                                settingKey: "video_engine.ipc_socket"
                                title: qsTr("mpv IPC 路径")
                                description: qsTr("默认留空表示每次换片重建进程；填写路径启用热切换。")
                                divider: false
                            }
                            C.ArgumentsSetting {
                                Layout.fillWidth: true
                                visible: !root.engineVideoTab
                                settingKey: "image_engine.awww_args"
                                title: qsTr("awww 参数")
                            }
                        }
                    }

                    // ========================================================
                    // 分区 2：显存保护
                    // ========================================================
                    ColumnLayout {
                        visible: root.section === 2
                        Layout.fillWidth: true
                        spacing: 14

                        Text {
                            text: qsTr("显存保护")
                            textFormat: Text.PlainText
                            color: App.Theme.text
                            font.pixelSize: 18
                            font.weight: Font.DemiBold
                        }

                        // 自动降级配置
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 8

                                Text {
                                    text: qsTr("自动降级策略")
                                    textFormat: Text.PlainText
                                    color: App.Theme.text
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("启用显存保护")
                                    description: qsTr("显存余量低于降级阈值时自动切换静态图片释放显存，恢复充裕后自动还原动态视频。")
                                    Switch {
                                        checked: ConfigManager.vramEnabled
                                        enabled: DaemonState.daemonConnected
                                        onClicked: ConfigManager.setVramEnabled(checked)
                                    }
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("显存读取来源")
                                    C.ConfigChoice {
                                        settingKey: "vram.backend"
                                        values: ["auto", "custom"]
                                        labels: [qsTr("自动检测"), qsTr("自定义命令")]
                                        fallbackValue: "auto"
                                    }
                                }

                                C.TextSetting {
                                    id: vramCommandSetting
                                    Layout.fillWidth: true
                                    visible: ConfigManager.vramBackend === "custom"
                                    title: qsTr("自定义读取命令")
                                    settingKey: "vram.custom_command"
                                }

                                C.NumberSetting {
                                    Layout.fillWidth: true
                                    title: qsTr("降级阈值（可用显存低于）")
                                    settingKey: "vram.threshold_percent"
                                    defaultValue: 25
                                    minValue: 5
                                    maxValue: 50
                                    unit: "%"
                                }

                                C.NumberSetting {
                                    Layout.fillWidth: true
                                    title: qsTr("恢复阈值（可用显存高于）")
                                    settingKey: "vram.recovery_percent"
                                    defaultValue: 40
                                    minValue: 20
                                    maxValue: 80
                                    unit: "%"
                                }

                                C.NumberSetting {
                                    Layout.fillWidth: true
                                    title: qsTr("检测间隔")
                                    settingKey: "vram.check_interval"
                                    defaultValue: 2
                                    minValue: 1
                                    maxValue: 60
                                    unit: qsTr("秒")
                                }

                                C.NumberSetting {
                                    Layout.fillWidth: true
                                    title: qsTr("恢复冷却时长")
                                    settingKey: "vram.cooldown_seconds"
                                    defaultValue: 30
                                    minValue: 10
                                    maxValue: 600
                                    unit: qsTr("秒")
                                    divider: false
                                }
                            }
                        }

                        // 手动覆盖与读取探针
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 12

                                Text {
                                    text: qsTr("手动覆盖与读取探测")
                                    textFormat: Text.PlainText
                                    color: App.Theme.text
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("手动覆盖当前显存态")
                                    description: qsTr("适合启动大型游戏或训练任务前手动降级，完成后重置回自动检测。")
                                    C.UiButton {
                                        text: qsTr("强制降级")
                                        kind: "outline"
                                        enabled: DaemonState.daemonConnected
                                        onClicked: Frontend.vramOverride("downgrade")
                                    }
                                    C.UiButton {
                                        text: qsTr("强制恢复")
                                        kind: "outline"
                                        enabled: DaemonState.daemonConnected
                                        onClicked: Frontend.vramOverride("upgrade")
                                    }
                                    C.UiButton {
                                        text: qsTr("恢复自动")
                                        kind: "tonal"
                                        enabled: DaemonState.daemonConnected
                                        onClicked: Frontend.vramOverride("reset")
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("探测当前显存读取源（不保存草稿，也不改变播放模式）。")
                                        textFormat: Text.PlainText
                                        color: App.Theme.textSecondary
                                        font.pixelSize: 11
                                        wrapMode: Text.Wrap
                                    }
                                    C.UiButton {
                                        text: qsTr("立即探测")
                                        iconName: "bolt"
                                        kind: "tonal"
                                        enabled: DaemonState.daemonConnected
                                            && Frontend.pending.indexOf("TestVram") < 0
                                            && ConfigManager.pendingKeys.indexOf("vram.backend") < 0
                                        onClicked: Frontend.testVram(ConfigManager.vramBackend, vramCommandSetting.draftValue)
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: probeText.implicitHeight + 18
                                    radius: 9
                                    color: App.Theme.input
                                    Text {
                                        id: probeText
                                        anchors.fill: parent
                                        anchors.margins: 9
                                        textFormat: Text.PlainText
                                        font.pixelSize: 12
                                        wrapMode: Text.Wrap
                                        color: Frontend.vramTest.success ? App.Theme.success : App.Theme.textSecondary
                                        text: Frontend.pending.indexOf("TestVram") >= 0
                                            ? qsTr("正在探测显存信息…")
                                            : Object.keys(Frontend.vramTest).length === 0
                                                ? qsTr("尚未执行探测")
                                                : Frontend.vramTest.success
                                                    ? qsTr("探测成功：已用 %1 / %2 MB").arg(Frontend.vramTest.used_mb).arg(Frontend.vramTest.total_mb)
                                                    : qsTr("探测失败：%1").arg(Frontend.vramTest.error || "")
                                    }
                                }
                            }
                        }
                    }

                    // ========================================================
                    // 分区 3：自动化 (Hooks)
                    // ========================================================
                    ColumnLayout {
                        visible: root.section === 3
                        Layout.fillWidth: true
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: qsTr("自动化 Hooks")
                                    textFormat: Text.PlainText
                                    color: App.Theme.text
                                    font.pixelSize: 18
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: qsTr("壁纸切换或模式变化时触发外部脚本（如 matugen 主题联动）。未配置 output 的规则默认仅响应主屏。")
                                    textFormat: Text.PlainText
                                    color: App.Theme.textSecondary
                                    font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                }
                            }
                            C.UiButton {
                                text: qsTr("编辑 hooks.toml")
                                iconName: "folder"
                                onClicked: Frontend.openHooksFile()
                            }
                            C.UiButton {
                                text: qsTr("热重载")
                                iconName: "refresh"
                                kind: "tonal"
                                enabled: DaemonState.daemonConnected && Frontend.pending.indexOf("ReloadHooks") < 0
                                onClicked: Frontend.reloadHooks()
                            }
                        }

                        Text {
                            visible: Frontend.hooksError.length > 0
                            text: Frontend.hooksError
                            textFormat: Text.PlainText
                            color: App.Theme.error
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }

                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: qsTr("已加载规则")
                                        textFormat: Text.PlainText
                                        color: App.Theme.text
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: qsTr("%1 条").arg(Frontend.hooks.length)
                                        textFormat: Text.PlainText
                                        color: App.Theme.textSecondary
                                        font.pixelSize: 11
                                    }
                                    Item { Layout.fillWidth: true }
                                }

                                Text {
                                    visible: Frontend.hooks.length === 0
                                    text: DaemonState.daemonConnected
                                        ? qsTr("尚未配置任何 Hook。点击「编辑 hooks.toml」添加规则后热重载即可生效。")
                                        : qsTr("连接壁纸服务后查看已加载的自动化规则。")
                                    textFormat: Text.PlainText
                                    color: App.Theme.textSecondary
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                    Layout.topMargin: 6
                                    Layout.bottomMargin: 6
                                }

                                Repeater {
                                    model: Frontend.hooks
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: hookCardCol.implicitHeight + 22
                                        radius: 10
                                        color: App.Theme.stageSurface
                                        border.color: App.Theme.borderSubtle

                                        ColumnLayout {
                                            id: hookCardCol
                                            anchors.fill: parent
                                            anchors.margins: 12
                                            spacing: 8

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8
                                                Rectangle {
                                                    width: 8
                                                    height: 8
                                                    radius: 4
                                                    color: modelData.enabled ? App.Theme.success : App.Theme.textDisabled
                                                }
                                                Text {
                                                    text: modelData.name || "—"
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.text
                                                    font.pixelSize: 13
                                                    font.weight: Font.Medium
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                }
                                                // 生效屏幕范围徽标（v7.0.0）
                                                Rectangle {
                                                    height: 22
                                                    implicitWidth: scopeTxt.implicitWidth + 14
                                                    radius: 11
                                                    color: App.Theme.accentContainer
                                                    Text {
                                                        id: scopeTxt
                                                        anchors.centerIn: parent
                                                        text: root.hookScopeLabel(modelData)
                                                        textFormat: Text.PlainText
                                                        color: App.Theme.accent
                                                        font.pixelSize: 10
                                                        font.weight: Font.Medium
                                                    }
                                                }
                                                Rectangle {
                                                    height: 22
                                                    implicitWidth: eventTxt.implicitWidth + 14
                                                    radius: 11
                                                    color: App.Theme.input
                                                    Text {
                                                        id: eventTxt
                                                        anchors.centerIn: parent
                                                        text: modelData.on || ""
                                                        textFormat: Text.PlainText
                                                        color: App.Theme.textSecondary
                                                        font.pixelSize: 10
                                                    }
                                                }
                                            }

                                            Text {
                                                text: modelData.command || ""
                                                textFormat: Text.PlainText
                                                color: App.Theme.textSecondary
                                                font.family: "monospace"
                                                font.pixelSize: 11
                                                wrapMode: Text.WrapAnywhere
                                                Layout.fillWidth: true
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 12
                                                Text {
                                                    text: qsTr("模式：%1").arg(modelData.mode || qsTr("全部"))
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.textSecondary
                                                    font.pixelSize: 10
                                                }
                                                Text {
                                                    visible: !!modelData.trigger && modelData.trigger.length > 0
                                                    text: qsTr("触发：%1").arg((modelData.trigger || []).join(", "))
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.textSecondary
                                                    font.pixelSize: 10
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    text: qsTr("超时 %1s").arg(modelData.timeout || 0)
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.textSecondary
                                                    font.pixelSize: 10
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ========================================================
                    // 分区 4：诊断与日志
                    // ========================================================
                    ColumnLayout {
                        visible: root.section === 4
                        Layout.fillWidth: true
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: qsTr("诊断与日志")
                                textFormat: Text.PlainText
                                color: App.Theme.text
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                            }
                            C.UiButton {
                                text: qsTr("重启服务")
                                iconName: "refresh"
                                kind: "outline"
                                enabled: DaemonState.daemonConnected
                                onClicked: LianwallApp.restartService()
                            }
                        }

                        // 服务与协议摘要
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 10

                                Text {
                                    text: qsTr("服务与 Wayland 协议")
                                    textFormat: Text.PlainText
                                    color: App.Theme.text
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("守护进程状态")
                                    Text {
                                        text: DaemonState.daemonConnected
                                            ? qsTr("已连接 · 协议 v%1 · 运行 %2").arg(DaemonState.protocolVersion).arg(root.formatUptime(DaemonState.uptimeSecs))
                                            : qsTr("未连接")
                                        textFormat: Text.PlainText
                                        color: DaemonState.daemonConnected ? App.Theme.success : App.Theme.textSecondary
                                        font.pixelSize: 12
                                    }
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Repeater {
                                        model: [
                                            { key: "layer_shell", label: "wlr-layer-shell" },
                                            { key: "viewporter", label: "wp-viewporter" },
                                            { key: "fractional_scale", label: "fractional-scale" },
                                            { key: "presentation_time", label: "presentation-time" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool supported: Boolean(Frontend.outputProtocols[modelData.key])
                                            height: 24
                                            implicitWidth: protoRow.implicitWidth + 16
                                            radius: 12
                                            color: supported ? App.Theme.successContainer : App.Theme.input
                                            RowLayout {
                                                id: protoRow
                                                anchors.centerIn: parent
                                                spacing: 5
                                                Rectangle {
                                                    width: 6
                                                    height: 6
                                                    radius: 3
                                                    color: supported ? App.Theme.success : App.Theme.textDisabled
                                                }
                                                Text {
                                                    text: modelData.label
                                                    textFormat: Text.PlainText
                                                    color: supported ? App.Theme.success : App.Theme.textSecondary
                                                    font.pixelSize: 11
                                                    font.family: "monospace"
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // 每屏实时渲染管线统计
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: qsTr("各屏幕渲染诊断")
                                        textFormat: Text.PlainText
                                        color: App.Theme.text
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                        Layout.fillWidth: true
                                    }
                                    C.UiButton {
                                        text: qsTr("刷新")
                                        iconName: "refresh"
                                        kind: "flat"
                                        enabled: DaemonState.daemonConnected
                                        onClicked: OutputStage.refresh()
                                    }
                                }

                                Text {
                                    visible: OutputStage.count === 0
                                    text: qsTr("暂无活跃屏幕诊断数据。")
                                    textFormat: Text.PlainText
                                    color: App.Theme.textSecondary
                                    font.pixelSize: 12
                                }

                                Repeater {
                                    model: OutputStage
                                    delegate: Rectangle {
                                        required property string outputName
                                        required property int outputWidth
                                        required property int outputHeight
                                        required property real outputRefreshHz
                                        required property string outputMode
                                        required property string outputPhase
                                        required property string outputDecoder
                                        required property string outputFallbackReason
                                        required property string outputLastError
                                        required property var outputStatistics

                                        readonly property var stats: outputStatistics || ({})

                                        Layout.fillWidth: true
                                        implicitHeight: diagCol.implicitHeight + 22
                                        radius: 10
                                        color: App.Theme.stageSurface
                                        border.color: App.Theme.borderSubtle

                                        ColumnLayout {
                                            id: diagCol
                                            anchors.fill: parent
                                            anchors.margins: 12
                                            spacing: 6

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8
                                                Text {
                                                    text: outputName
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.text
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                }
                                                Text {
                                                    text: outputWidth + "×" + outputHeight
                                                        + (outputRefreshHz > 0 ? (" @ " + Math.round(outputRefreshHz) + "Hz") : "")
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.textSecondary
                                                    font.pixelSize: 11
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    text: (outputDecoder.length > 0 ? (outputDecoder + " · ") : "") + outputPhase
                                                    textFormat: Text.PlainText
                                                    color: outputPhase === "failed" ? App.Theme.error : App.Theme.success
                                                    font.pixelSize: 11
                                                    font.family: "monospace"
                                                }
                                            }

                                            Flow {
                                                Layout.fillWidth: true
                                                spacing: 14
                                                Text {
                                                    text: qsTr("模式：%1").arg(outputMode)
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.textSecondary
                                                    font.pixelSize: 11
                                                }
                                                Text {
                                                    text: qsTr("呈现帧：%1").arg(stats.video_frames !== undefined ? stats.video_frames : (stats.frames !== undefined ? stats.frames : "—"))
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.textSecondary
                                                    font.pixelSize: 11
                                                }
                                                Text {
                                                    text: qsTr("丢帧：%1").arg(stats.video_dropped !== undefined ? stats.video_dropped : "—")
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.textSecondary
                                                    font.pixelSize: 11
                                                }
                                                Text {
                                                    text: qsTr("硬解 / 软解：%1 / %2")
                                                        .arg(stats.video_hardware_frames !== undefined ? stats.video_hardware_frames : "—")
                                                        .arg(stats.video_software_frames !== undefined ? stats.video_software_frames : "—")
                                                    textFormat: Text.PlainText
                                                    color: App.Theme.textSecondary
                                                    font.pixelSize: 11
                                                }
                                            }

                                            Text {
                                                visible: outputFallbackReason.length > 0
                                                text: qsTr("解码回退原因：%1").arg(outputFallbackReason)
                                                textFormat: Text.PlainText
                                                color: App.Theme.warning
                                                font.pixelSize: 11
                                                wrapMode: Text.Wrap
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                visible: outputLastError.length > 0
                                                text: qsTr("最近错误：%1").arg(outputLastError)
                                                textFormat: Text.PlainText
                                                color: App.Theme.error
                                                font.pixelSize: 11
                                                wrapMode: Text.Wrap
                                                Layout.fillWidth: true
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // 守护进程实时日志查看器
                        C.UiCard {
                            Layout.fillWidth: true
                            ColumnLayout {
                                width: parent.width
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Text {
                                        text: qsTr("运行日志")
                                        textFormat: Text.PlainText
                                        color: App.Theme.text
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                        Layout.fillWidth: true
                                    }

                                    C.UiComboBox {
                                        implicitWidth: 110
                                        readonly property var lvls: ["", "error", "warn", "info", "debug"]
                                        model: [qsTr("全部级别"), "Error", "Warn", "Info", "Debug"]
                                        currentIndex: Math.max(0, lvls.indexOf(root.selectedLogLevel))
                                        enabled: DaemonState.daemonConnected
                                        onActivated: {
                                            root.selectedLogLevel = lvls[index]
                                            Frontend.refreshLogs(root.selectedLogLevel)
                                        }
                                    }

                                    C.UiButton {
                                        iconName: "refresh"
                                        kind: "flat"
                                        hint: qsTr("刷新日志")
                                        enabled: DaemonState.daemonConnected
                                        onClicked: Frontend.refreshLogs(root.selectedLogLevel)
                                    }

                                    C.UiButton {
                                        text: qsTr("导出")
                                        kind: "outline"
                                        enabled: Frontend.logs.length > 0
                                        onClicked: Frontend.exportLogs()
                                    }

                                    C.UiButton {
                                        iconName: "folder"
                                        kind: "flat"
                                        hint: qsTr("打开日志目录")
                                        onClicked: Frontend.openLogsDirectory()
                                    }
                                }

                                C.SettingRow {
                                    Layout.fillWidth: true
                                    title: qsTr("守护进程日志级别")
                                    description: Frontend.logEnvironmentOverride
                                        ? qsTr("当前已被 RUST_LOG 环境变量覆盖（%1）。").arg(Frontend.logFilter)
                                        : qsTr("调整 lianwalld 写入日志的详细程度。")
                                    C.ConfigChoice {
                                        settingKey: "daemon.log_level"
                                        values: ["trace", "debug", "info", "warn", "error"]
                                        labels: ["Trace", "Debug", "Info", "Warn", "Error"]
                                        fallbackValue: "info"
                                    }
                                }

                                Text {
                                    visible: Frontend.logsError.length > 0
                                    text: Frontend.logsError
                                    textFormat: Text.PlainText
                                    color: App.Theme.error
                                    font.pixelSize: 11
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 220
                                    radius: 10
                                    color: App.Theme.input
                                    border.color: App.Theme.borderSubtle
                                    clip: true

                                    ListView {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        model: Frontend.logs
                                        clip: true
                                        spacing: 3
                                        ScrollBar.vertical: C.StyledScrollBar {}

                                        delegate: Text {
                                            required property var modelData
                                            width: ListView.view.width - 12
                                            text: (modelData.timestamp ? (modelData.timestamp + " ") : "") + (modelData.line || "")
                                            textFormat: Text.PlainText
                                            color: App.Theme.text
                                            font.family: "monospace"
                                            font.pixelSize: 10
                                            wrapMode: Text.WrapAnywhere
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: Frontend.logs.length === 0
                                            text: qsTr("暂无日志条目，点击右上角刷新加载。")
                                            textFormat: Text.PlainText
                                            color: App.Theme.textSecondary
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
