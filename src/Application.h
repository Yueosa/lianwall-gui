#pragma once

/// @file Application.h
/// @brief 应用程序主类
///
/// 管理 DaemonClient / DaemonState / ConfigManager 生命周期。
/// 系统托盘（QSystemTrayIcon）+ 托盘菜单。
/// 默认静默启动（只有托盘，不弹窗口）。
/// 关闭窗口 = 隐藏到托盘（不退出进程）。

#include <QObject>
#include <QApplication>
#include <QQmlApplicationEngine>
#include <QTranslator>
#include <QSystemTrayIcon>
#include <QMenu>

#include "DaemonTypes.h"

class FrontendState;
class DaemonClient;
class DaemonState;
class ConfigManager;
class WallpaperListModel;
class WallpaperFilterModel;
class WallpaperController;
class OutputStageModel;

class Application : public QObject {
    Q_OBJECT

    /// 壁纸/模式切换进行中（点击后为 true，匹配回执或连接错误后清除）
    Q_PROPERTY(bool wallpaperSwitching READ wallpaperSwitching NOTIFY wallpaperSwitchingChanged)

public:
    explicit Application(int &argc, char **argv);
    ~Application();

    /// 完整初始化（在单实例检测通过后调用）
    void init(const QString &socketPath = QString());

    int exec();

    DaemonClient* daemonClient() const { return m_daemonClient; }
    DaemonState*  daemonState()  const { return m_daemonState; }
    ConfigManager* configManager() const { return m_configManager; }
    bool wallpaperSwitching() const;

public slots:
    /// 显示主窗口（从托盘恢复）
    void showMainWindow();
    /// 隐藏主窗口到托盘
    void hideMainWindow();
    /// 切换窗口可见性
    void toggleMainWindow();
    /// 真正退出应用（非隐藏）
    void quit();
    void restartService();
    Q_INVOKABLE void quitGui();
    /// 切换语言
    void switchLanguage(const QString &lang);

    // ====================================================================
    // QML 可调用的 Daemon 命令（转发到 DaemonClient）
    // ====================================================================

    Q_INVOKABLE void daemonNext();
    Q_INVOKABLE void daemonPrev();
    Q_INVOKABLE void daemonToggleLock();
    Q_INVOKABLE void daemonRescan();
    Q_INVOKABLE void daemonReloadConfig();
    Q_INVOKABLE void daemonSetMode(const QString &mode);
    Q_INVOKABLE void daemonPauseRotation();
    Q_INVOKABLE void daemonResumeRotation();
    Q_INVOKABLE void runSystemdCommand(const QString &action);

signals:
    void aboutToQuit();
    void wallpaperSwitchingChanged();

private:
    void initComponents(const QString &socketPath);
    void initSystemTray();
    void registerQmlTypes();
    void loadTranslations();
    void doFinalQuit();
    void updateTrayModeAction();

    // 托盘图标点击处理
    void onTrayActivated(QSystemTrayIcon::ActivationReason reason);

    bool m_quitting = false;
    QApplication *m_app;
    QQmlApplicationEngine *m_engine;
    QTranslator *m_translator;
    QList<QTranslator *> m_frameworkTranslators;

    // 核心组件
    FrontendState *m_frontend = nullptr;
    DaemonClient *m_daemonClient;
    DaemonState  *m_daemonState;
    ConfigManager *m_configManager;
    WallpaperController *m_wallpaperController = nullptr;

    // 壁纸模型
    WallpaperListModel  *m_wallpaperModel;
    WallpaperFilterModel *m_wallpaperFilterModel;
    OutputStageModel *m_outputStageModel = nullptr;

    // 系统托盘
    QSystemTrayIcon *m_trayIcon;
    QMenu *m_trayMenu;
    QAction *m_trayModeAction = nullptr;
    bool m_lockCommandInFlight = false;
};
