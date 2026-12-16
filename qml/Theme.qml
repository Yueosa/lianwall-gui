pragma Singleton
import QtQuick

QtObject {
    property string current: "lian"
    property string accentScheme: "iris"
    readonly property bool isDark: current === "lian-dark"
        || (current === "system" && Qt.styleHints.colorScheme === Qt.ColorScheme.Dark)

    // 品牌强调色（Iris / Pink / Blue）
    readonly property color accent: accentScheme === "blue"
        ? (isDark ? "#9CCAE4" : "#3E6D87")
        : accentScheme === "pink"
            ? (isDark ? "#EFAEC7" : "#A25873")
            : (isDark ? "#D0B0EA" : "#76508E")
    readonly property color accentHover: isDark ? Qt.lighter(accent, 1.07) : Qt.darker(accent, 1.08)
    readonly property color accentPressed: isDark ? Qt.darker(accent, 1.08) : Qt.darker(accent, 1.16)
    readonly property color accentContainer: accentScheme === "blue"
        ? (isDark ? "#233946" : "#E1EFF7")
        : accentScheme === "pink"
            ? (isDark ? "#462A37" : "#F8E4EC")
            : (isDark ? "#3D2E49" : "#EEE3F6")

    readonly property color primary: accent
    readonly property color primaryHover: accentHover
    readonly property color primaryPressed: accentPressed

    // 四层级画廊表面体系（Canvas / Stage / Surface / Elevated）
    readonly property color canvas: isDark ? "#131218" : "#F6F4FA"
    readonly property color background: canvas
    readonly property color stageSurface: isDark ? "#191721" : "#EEEAF5"
    readonly property color surface: isDark ? "#201D29" : "#FFFFFF"
    readonly property color surfaceElevated: isDark ? "#282433" : "#FFFFFF"
    readonly property color card: surface
    readonly property color popup: surfaceElevated
    readonly property color input: isDark ? "#2C2737" : "#F2EEF7"
    readonly property color pillBg: isDark ? "#252130" : "#EAE4F2"

    // 物理显示器边框与壁纸叠层遮罩
    readonly property color bezel: isDark ? "#0D0C12" : "#1D1B24"
    readonly property color bezelBorder: isDark ? "#332E40" : "#383345"
    readonly property color scrimDark: "#AE0B0A10"
    readonly property color glassBg: "#BF14121D"
    readonly property color glassBorder: "#38FFFFFF"

    // 文字层级
    readonly property color text: isDark ? "#EFE9F4" : "#25202C"
    readonly property color textSecondary: isDark ? "#A9A0B4" : "#746C7E"
    readonly property color textDisabled: isDark ? "#6B6275" : "#ADA4B6"
    readonly property color textOnAccent: isDark ? "#2B1836" : "#FFFFFF"
    readonly property color textOnPrimary: textOnAccent

    // 边框层级
    readonly property color borderSubtle: isDark ? "#2C2738" : "#EDE8F4"
    readonly property color border: isDark ? "#393347" : "#E4DDEE"
    readonly property color borderStrong: isDark ? "#524966" : "#CFC6DC"
    readonly property color borderFocus: accent
    readonly property color borderHover: accent
    readonly property color divider: borderSubtle

    // 语义色及柔和容器
    readonly property color success: isDark ? "#9AD0B3" : "#3F7A61"
    readonly property color successContainer: isDark ? "#1E3329" : "#E3F2EA"
    readonly property color warning: isDark ? "#ECC682" : "#9A6F22"
    readonly property color warningContainer: isDark ? "#3A2F1C" : "#FBF0DA"
    readonly property color error: isDark ? "#F2A0B2" : "#B2465B"
    readonly property color errorContainer: isDark ? "#3D2028" : "#FCE6EB"
    readonly property color info: accent

    // 兼容旧版令牌
    readonly property color navBar: surface
    readonly property color navBarSelected: accentContainer
    readonly property color scrollbar: isDark ? "#4E465A" : "#C7BDCE"
    readonly property color scrollbarHover: accent
    readonly property color shadow: isDark ? "#40000000" : "#181B1626"
    readonly property color cardHover: isDark ? "#2D2838" : "#F1ECF7"
    readonly property color cardSelected: accentContainer
    readonly property color cardLocked: cardHover
    readonly property color cardCooling: input
    readonly property color mtfBlue: "#5BCEFA"
    readonly property color mtfPink: "#F5A9B8"
    readonly property color mtfWhite: "#FFFFFF"

    // 圆角与间距
    readonly property int radiusSmall: 6
    readonly property int radiusMedium: 10
    readonly property int radiusLarge: 14
    readonly property int radiusXl: 18
    readonly property int radiusPill: 999

    readonly property int spacingTiny: 4
    readonly property int spacingSmall: 8
    readonly property int spacingMedium: 16
    readonly property int spacingLarge: 24

    // 字体排版阶梯
    readonly property int fontSizeXs: 11
    readonly property int fontSizeSmall: 11
    readonly property int fontSizeMedium: 13
    readonly property int fontSizeBody: 13
    readonly property int fontSizeLarge: 15
    readonly property int fontSizeCardTitle: 15
    readonly property int fontSizeTitle: 18
    readonly property int fontSizePageTitle: 20
    readonly property int fontSizeHeader: 22

    readonly property var gradientAccent: Gradient {
        GradientStop { position: 0; color: "#5BCEFA" }
        GradientStop { position: 1; color: "#F5A9B8" }
    }
}
