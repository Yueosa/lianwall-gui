#pragma once

/// @file OutputStageModel.h
/// @brief 多屏可视化舞台与单屏控制模型（v3.0.0）
///
/// 聚合 GetOutputs 几何拓扑、GetOutputPlayback 实时播放状态以及
/// multi_output 配置覆盖，为 ScreensPage / GalleryPage 提供统一的
/// QAbstractListModel 与单屏/批量操作入口。
/// 当后端使用外部引擎（mpvpaper / awww）时，自动降级为单屏统一舞台。

#include "DaemonTypes.h"

#include <QAbstractListModel>
#include <QHash>
#include <QJsonObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>
#include <QVector>

class ConfigManager;
class DaemonClient;
class DaemonState;
class FrontendState;
class WallpaperListModel;

class OutputStageModel : public QAbstractListModel
{
    Q_OBJECT

    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(QString selectedOutput READ selectedOutput WRITE setSelectedOutput NOTIFY selectedOutputChanged)
    Q_PROPERTY(QVariantMap selectedItem READ selectedItem NOTIFY selectedItemChanged)
    Q_PROPERTY(QString primaryOutput READ primaryOutput NOTIFY primaryOutputChanged)
    Q_PROPERTY(bool multiOutputCapable READ multiOutputCapable NOTIFY backendModeChanged)
    Q_PROPERTY(bool externalBackendActive READ externalBackendActive NOTIFY backendModeChanged)
    Q_PROPERTY(int detectedMonitorCount READ detectedMonitorCount NOTIFY detectedMonitorCountChanged)
    Q_PROPERTY(bool batchBusy READ batchBusy NOTIFY batchBusyChanged)
    Q_PROPERTY(bool hasAnyVramDegraded READ hasAnyVramDegraded NOTIFY hasAnyVramDegradedChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        DescriptionRole,
        LogicalXRole,
        LogicalYRole,
        LogicalWidthRole,
        LogicalHeightRole,
        HasPositionRole,
        PhysicalWidthRole,
        PhysicalHeightRole,
        RefreshHzRole,
        TransformRole,
        OrientationRole,
        NativeSelectableRole,
        IsPrimaryRole,
        IsConnectedRole,
        ModeRole,
        CurrentPathRole,
        CurrentTitleRole,
        CurrentFilenameRole,
        PhaseRole,
        DecoderRole,
        RequestedDecodeRole,
        FallbackReasonRole,
        LastErrorRole,
        StatisticsRole,
        RotationIntervalRole,
        PausedRole,
        SavedIntervalRole,
        NextSwitchSecsRole,
        CanGoBackRole,
        CanGoForwardRole,
        VramDegradedRole,
        BusyRole,
        EffectiveFitRole,
        FitOverrideRole,
        DecodeOverrideRole,
        ModeOverrideRole,
    };

    explicit OutputStageModel(DaemonClient *client,
                              DaemonState *daemonState,
                              FrontendState *frontendState,
                              ConfigManager *configManager,
                              WallpaperListModel *wallpaperModel = nullptr,
                              QObject *parent = nullptr);

    // --- QAbstractListModel ---
    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    // --- Properties ---
    int count() const { return m_items.size(); }
    QString selectedOutput() const { return m_selectedOutput; }
    void setSelectedOutput(const QString &output);
    QVariantMap selectedItem() const;
    QString primaryOutput() const { return m_primaryOutput; }
    bool multiOutputCapable() const { return m_multiOutputCapable; }
    bool externalBackendActive() const { return m_externalBackendActive; }
    int detectedMonitorCount() const { return m_detectedMonitorCount; }
    bool batchBusy() const { return m_batchBusy; }
    bool hasAnyVramDegraded() const { return m_hasAnyVramDegraded; }
    bool loading() const { return m_loading; }
    QString error() const { return m_error; }

    // --- QML Actions ---
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshOutput(const QString &output);
    Q_INVOKABLE void selectOutput(const QString &output);
    Q_INVOKABLE QVariantMap outputInfo(const QString &output) const;
    Q_INVOKABLE QStringList outputNames() const;

    Q_INVOKABLE void setOutputWallpaper(const QString &output, const QString &path);
    Q_INVOKABLE void setOutputMode(const QString &output, const QString &mode);
    Q_INVOKABLE void nextOutput(const QString &output);
    Q_INVOKABLE void prevOutput(const QString &output);
    Q_INVOKABLE void setOutputRotation(const QString &output, int intervalSecs);
    Q_INVOKABLE void toggleOutputPause(const QString &output);
    Q_INVOKABLE void stepAllOutputs(bool backwards = false);

    Q_INVOKABLE void setPrimaryOutput(const QString &output);
    Q_INVOKABLE void setOutputFitOverride(const QString &output, const QString &fit);
    Q_INVOKABLE void setOutputDecodeOverride(const QString &output, const QString &decode);
    Q_INVOKABLE void setOutputModeOverride(const QString &output, const QString &mode);
    Q_INVOKABLE void switchToNativeMultiOutput();

signals:
    void countChanged();
    void selectedOutputChanged();
    void selectedItemChanged();
    void primaryOutputChanged();
    void backendModeChanged();
    void detectedMonitorCountChanged();
    void batchBusyChanged();
    void hasAnyVramDegradedChanged();
    void loadingChanged();
    void errorChanged();
    void operationError(const QString &message);
    void toastMessage(const QString &message, bool isError = false);

private:
    struct OutputItem {
        QString name;
        QString description;
        int logicalX = 0;
        int logicalY = 0;
        int logicalWidth = 0;
        int logicalHeight = 0;
        bool hasPosition = false;
        int physicalWidth = 0;
        int physicalHeight = 0;
        int refreshMillihz = 0;
        int integerScale = 1;
        int transform = 0;
        bool nativeSelectable = true;
        bool isPrimary = false;
        bool isConnected = true;

        QString mode = QStringLiteral("Video");
        QString currentPath;
        QString phase = QStringLiteral("idle");
        QString decoder;
        QString requestedDecode;
        QString fallbackReason;
        QString lastError;
        QVariantMap statistics;
        quint64 revision = 0;
        int rotationIntervalSecs = 0;
        bool paused = false;
        int savedIntervalSecs = 0;
        int nextSwitchSecs = -1;
        bool canGoBack = false;
        bool canGoForward = false;
        bool vramDegraded = false;
        bool busy = false;
        bool playbackLoaded = false;

        int effectiveWidth() const;
        int effectiveHeight() const;
        QString orientation() const;
        double refreshHz() const;
        QString currentFilename() const;
        QString currentTitle() const;
    };

    void onConnectionChanged(bool connected);
    void onOutputsSnapshot(const QJsonObject &snapshot);
    void onDaemonEvent(const Daemon::DaemonEvent &event);
    void onBackendStateChanged();
    void onConfigChanged();
    void onExternalStateChanged();
    void onCountdownTick();
    void flushPendingRefreshes();

    void rebuildModelFromSnapshot();
    void syncExternalFallbackItem();
    void queryAllPlaybacks();
    void queryOutputPlayback(const QString &output);
    void applyOutputPlayback(const QString &output, const QJsonObject &payload);
    void scheduleOutputRefresh(const QString &output);
    void updatePrimaryFlags();
    void updateVramFlag();
    void syncWallpaperActiveOutputs();
    void setOutputBusy(const QString &output, bool busy);
    int indexOfOutput(const QString &output) const;
    QVariantMap itemToVariantMap(const OutputItem &item) const;
    QString effectiveFitFor(const QString &output) const;
    QString overrideValueFor(const QString &output, const QString &key) const;
    int defaultIntervalForMode(const QString &mode) const;
    void evaluateBackendCapability();

    DaemonClient *m_client = nullptr;
    DaemonState *m_daemonState = nullptr;
    FrontendState *m_frontendState = nullptr;
    ConfigManager *m_configManager = nullptr;
    WallpaperListModel *m_wallpaperModel = nullptr;

    QVector<OutputItem> m_items;
    QJsonObject m_lastOutputsSnapshot;
    bool m_hasOutputsSnapshot = false;

    QString m_selectedOutput;
    QString m_primaryOutput;
    bool m_multiOutputCapable = true;
    bool m_externalBackendActive = false;
    int m_detectedMonitorCount = 0;
    bool m_batchBusy = false;
    bool m_hasAnyVramDegraded = false;
    bool m_loading = false;
    QString m_error;

    quint64 m_epoch = 0;
    QHash<QString, int> m_lastIntervals;
    QSet<QString> m_pendingRefreshOutputs;
    bool m_pendingRefreshAll = false;
    QTimer m_refreshCoalesceTimer;
    QTimer m_countdownTimer;
};
