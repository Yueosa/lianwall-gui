#pragma once

/// @file ConfigManager.h
/// @brief 配置管理器（重写版）
///
/// 双重职责：
/// 1. Daemon 配置：通过 DaemonClient 的 GetConfig/SetConfig 读写
/// 2. 本地 GUI 设置：通过 QSettings（主题、语言等）
///
/// Daemon 配置以 Q_PROPERTY 缓存，由 ConfigChanged 事件驱动更新。
/// daemon 未连接时所有 daemon 配置写操作静默失败。

#include <QObject>
#include <QSet>
#include <QVariantMap>
#include <QString>
#include <QJsonValue>
#include <QJsonObject>
#include <QStringList>

class DaemonClient;

class ConfigManager : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap document READ document NOTIFY documentChanged)
    Q_PROPERTY(QStringList pendingKeys READ pendingKeys NOTIFY pendingKeysChanged)


    // ========================================================================
    // Daemon 配置属性（来自 GetConfig）
    // ========================================================================

    // --- paths ---
    Q_PROPERTY(QString mode READ mode NOTIFY modeChanged)
    Q_PROPERTY(QString videoDir READ videoDir NOTIFY videoDirChanged)
    Q_PROPERTY(QString imageDir READ imageDir NOTIFY imageDirChanged)

    // --- video_engine ---
    Q_PROPERTY(int videoInterval READ videoInterval NOTIFY videoIntervalChanged)
    Q_PROPERTY(QString videoDisplay READ videoDisplay NOTIFY videoDisplayChanged)
    Q_PROPERTY(QStringList mpvpaperArgs READ mpvpaperArgs NOTIFY mpvpaperArgsChanged)
    Q_PROPERTY(QStringList mpvArgs READ mpvArgs NOTIFY mpvArgsChanged)

    // --- image_engine ---
    Q_PROPERTY(int imageInterval READ imageInterval NOTIFY imageIntervalChanged)
    Q_PROPERTY(QString imageOutputs READ imageOutputs NOTIFY imageOutputsChanged)
    Q_PROPERTY(QStringList awwwArgs READ awwwArgs NOTIFY awwwArgsChanged)

    // --- vram ---
    Q_PROPERTY(bool vramEnabled READ vramEnabled NOTIFY vramEnabledChanged)
    Q_PROPERTY(double vramThresholdPercent READ vramThresholdPercent NOTIFY vramThresholdChanged)
    Q_PROPERTY(double vramRecoveryPercent READ vramRecoveryPercent NOTIFY vramRecoveryChanged)
    Q_PROPERTY(int vramCheckInterval READ vramCheckInterval NOTIFY vramCheckIntervalChanged)
    Q_PROPERTY(int vramCooldownSeconds READ vramCooldownSeconds NOTIFY vramCooldownChanged)
    Q_PROPERTY(QString vramBackend READ vramBackend NOTIFY vramBackendChanged)
    Q_PROPERTY(QString vramCustomCommand READ vramCustomCommand NOTIFY vramCustomCommandChanged)

    // --- daemon ---
    Q_PROPERTY(QString logLevel READ logLevel NOTIFY logLevelChanged)

    // --- multi_output ---
    Q_PROPERTY(QString multiOutputPrimary READ multiOutputPrimary NOTIFY multiOutputChanged)
    Q_PROPERTY(QVariantMap multiOutputOutputs READ multiOutputOutputs NOTIFY multiOutputChanged)

    // --- 加载状态 ---
    Q_PROPERTY(bool configLoaded READ configLoaded NOTIFY configLoadedChanged)

    // ========================================================================
    // 本地 GUI 设置（QSettings）
    // ========================================================================
    Q_PROPERTY(QString theme READ theme WRITE setTheme NOTIFY themeChanged)
    Q_PROPERTY(QString accentColor READ accentColor WRITE setAccentColor NOTIFY accentColorChanged)
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY languageChanged)

public:
    QVariantMap document() const { return m_document.toVariantMap(); }
    QStringList pendingKeys() const { return m_pendingKeys.values(); }
    Q_INVOKABLE QVariant value(const QString &key, const QVariant &fallback = {}) const;
    Q_INVOKABLE void setValue(const QString &key, const QVariant &value);
    explicit ConfigManager(DaemonClient *client, QObject *parent = nullptr);

    // --- Daemon 配置 Getters ---
    QString mode() const { return m_mode; }
    QString videoDir() const { return m_videoDir; }
    QString imageDir() const { return m_imageDir; }
    int videoInterval() const { return m_videoInterval; }
    QString videoDisplay() const { return m_videoDisplay; }
    QStringList mpvpaperArgs() const { return m_mpvpaperArgs; }
    QStringList mpvArgs() const { return m_mpvArgs; }
    int imageInterval() const { return m_imageInterval; }
    QString imageOutputs() const { return m_imageOutputs; }
    QStringList awwwArgs() const { return m_awwwArgs; }
    bool vramEnabled() const { return m_vramEnabled; }
    double vramThresholdPercent() const { return m_vramThreshold; }
    double vramRecoveryPercent() const { return m_vramRecovery; }
    int vramCheckInterval() const { return m_vramCheckInterval; }
    int vramCooldownSeconds() const { return m_vramCooldown; }
    QString vramBackend() const { return m_vramBackend; }
    QString vramCustomCommand() const { return m_vramCustomCommand; }
    QString logLevel() const { return m_logLevel; }
    QString multiOutputPrimary() const { return m_multiOutputPrimary; }
    QVariantMap multiOutputOutputs() const { return m_multiOutputOutputs.toVariantMap(); }
    Q_INVOKABLE QVariantMap outputOverride(const QString &output) const;
    Q_INVOKABLE void setMultiOutputPrimary(const QString &output);
    Q_INVOKABLE void setOutputOverride(const QString &output, const QVariantMap &patch);
    bool configLoaded() const { return m_configLoaded; }

    // --- 本地设置 Getters ---
    QString theme() const;
    QString accentColor() const;
    QString language() const;

    // --- 本地设置 Setters ---
    Q_INVOKABLE void setTheme(const QString &theme);
    Q_INVOKABLE void setAccentColor(const QString &accent);
    Q_INVOKABLE void setLanguage(const QString &lang);

    // ========================================================================
    // QML 可调用的 Daemon 配置写操作
    // ========================================================================

    Q_INVOKABLE void setMode(const QString &mode);
    Q_INVOKABLE void setVideoInterval(int secs);
    Q_INVOKABLE void setVideoDisplay(const QString &display);
    Q_INVOKABLE void setMpvpaperArgs(const QStringList &args);
    Q_INVOKABLE void setMpvArgs(const QStringList &args);
    Q_INVOKABLE void setImageInterval(int secs);
    Q_INVOKABLE void setImageOutputs(const QString &outputs);
    Q_INVOKABLE void setAwwwArgs(const QStringList &args);
    Q_INVOKABLE void setVramEnabled(bool enabled);
    Q_INVOKABLE void setVramThresholdPercent(double percent);
    Q_INVOKABLE void setVramRecoveryPercent(double percent);
    Q_INVOKABLE void setVramCheckInterval(int secs);
    Q_INVOKABLE void setVramCooldownSeconds(int secs);
    Q_INVOKABLE void setVramBackend(const QString &backend);
    Q_INVOKABLE void setVramCustomCommand(const QString &command);
    Q_INVOKABLE void setLogLevel(const QString &level);

    /// 手动重新加载全部配置
    Q_INVOKABLE void reload();

    /// 打开壁纸目录（当前模式）
    Q_INVOKABLE void openCurrentWallpaperDir();

    /// 打开指定路径的目录
    Q_INVOKABLE void openDirectory(const QString &path);

    /// 获取配置文件目录 (~/.config/lianwall)
    Q_INVOKABLE QString configDirPath() const;

    /// 获取缓存目录 (~/.cache/lianwall)
    Q_INVOKABLE QString cacheDirPath() const;

signals:
    void documentChanged();
    void pendingKeysChanged();
    void writeFinished(const QString &key, bool success, const QString &message);
    // Daemon 配置
    void modeChanged();
    void videoDirChanged();
    void imageDirChanged();
    void videoIntervalChanged();
    void videoDisplayChanged();
    void mpvpaperArgsChanged();
    void mpvArgsChanged();
    void imageIntervalChanged();
    void imageOutputsChanged();
    void awwwArgsChanged();
    void vramEnabledChanged();
    void vramThresholdChanged();
    void vramRecoveryChanged();
    void vramCheckIntervalChanged();
    void vramCooldownChanged();
    void vramBackendChanged();
    void vramCustomCommandChanged();
    void logLevelChanged();
    void multiOutputChanged();
    void configLoadedChanged();

    // 本地设置
    void themeChanged(const QString &theme);
    void accentColorChanged(const QString &accent);
    void languageChanged(const QString &lang);

    /// 配置操作错误
    void errorOccurred(const QString &message);

private slots:
    void onDaemonConnected(bool connected);

private:
    /// 从完整 JSON 解析所有配置
    void applyFullConfig(const QJsonObject &config);

    /// 应用单个键值变更
    void applySingleKey(const QString &key, const QJsonValue &value);

    /// 发送 SetConfig 请求
    void sendSetConfig(const QString &key, const QJsonValue &value);

    QJsonObject m_document;
    QSet<QString> m_pendingKeys;
    DaemonClient *m_client;
    bool m_configLoaded = false;
    bool m_reloadInFlight = false;
    bool m_reloadPending = false;
    quint64 m_reloadGeneration = 0;
    quint64 m_revision = 0;

    // Daemon 配置缓存
    QString m_mode = QStringLiteral("Video");
    QString m_videoDir;
    QString m_imageDir;
    int m_videoInterval = 600;
    QString m_videoDisplay = QStringLiteral("*");
    QStringList m_mpvpaperArgs;
    QStringList m_mpvArgs;
    int m_imageInterval = 600;
    QString m_imageOutputs;
    QStringList m_awwwArgs;
    bool m_vramEnabled = false;
    double m_vramThreshold = 25.0;
    double m_vramRecovery = 40.0;
    int m_vramCheckInterval = 2;
    int m_vramCooldown = 30;
    QString m_vramBackend = QStringLiteral("auto");
    QString m_vramCustomCommand;
    QString m_logLevel = QStringLiteral("info");
    QString m_multiOutputPrimary;
    QJsonObject m_multiOutputOutputs;
};
