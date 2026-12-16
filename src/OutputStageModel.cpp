#include "OutputStageModel.h"

#include "ConfigManager.h"
#include "DaemonClient.h"
#include "DaemonState.h"
#include "FrontendState.h"
#include "WallpaperListModel.h"

#include <QDebug>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QRect>
#include <QScreen>

namespace {

bool isRotatedTransform(int transform)
{
    return transform == 1 || transform == 3 || transform == 5 || transform == 7;
}

QScreen *findQtScreenByName(const QString &name)
{
    if (name.isEmpty() || !qobject_cast<QGuiApplication *>(QCoreApplication::instance()))
        return nullptr;
    const auto screens = QGuiApplication::screens();
    for (QScreen *screen : screens) {
        if (screen && screen->name() == name)
            return screen;
    }
    return nullptr;
}

} // namespace

// ============================================================================
// OutputItem 派生属性
// ============================================================================

int OutputStageModel::OutputItem::effectiveWidth() const
{
    if (logicalWidth > 0)
        return logicalWidth;
    if (physicalWidth > 0 && physicalHeight > 0)
        return isRotatedTransform(transform) ? physicalHeight : physicalWidth;
    return 1920;
}

int OutputStageModel::OutputItem::effectiveHeight() const
{
    if (logicalHeight > 0)
        return logicalHeight;
    if (physicalWidth > 0 && physicalHeight > 0)
        return isRotatedTransform(transform) ? physicalWidth : physicalHeight;
    return 1080;
}

QString OutputStageModel::OutputItem::orientation() const
{
    const double w = static_cast<double>(effectiveWidth());
    const double h = static_cast<double>(effectiveHeight());
    if (h > w * 1.05)
        return QStringLiteral("portrait");
    if (w > h * 1.05)
        return QStringLiteral("landscape");
    return QStringLiteral("square");
}

double OutputStageModel::OutputItem::refreshHz() const
{
    return refreshMillihz > 0 ? static_cast<double>(refreshMillihz) / 1000.0 : 0.0;
}

QString OutputStageModel::OutputItem::currentFilename() const
{
    return currentPath.isEmpty() ? QString() : QFileInfo(currentPath).fileName();
}

QString OutputStageModel::OutputItem::currentTitle() const
{
    if (currentPath.isEmpty())
        return QString();
    const QFileInfo fi(currentPath);
    const QString base = fi.completeBaseName();
    return base.isEmpty() ? fi.fileName() : base;
}

// ============================================================================
// 构造
// ============================================================================

OutputStageModel::OutputStageModel(DaemonClient *client,
                                   DaemonState *daemonState,
                                   FrontendState *frontendState,
                                   ConfigManager *configManager,
                                   WallpaperListModel *wallpaperModel,
                                   QObject *parent)
    : QAbstractListModel(parent)
    , m_client(client)
    , m_daemonState(daemonState)
    , m_frontendState(frontendState)
    , m_configManager(configManager)
    , m_wallpaperModel(wallpaperModel)
{
    m_refreshCoalesceTimer.setSingleShot(true);
    m_refreshCoalesceTimer.setInterval(120);
    connect(&m_refreshCoalesceTimer, &QTimer::timeout,
            this, &OutputStageModel::flushPendingRefreshes);

    m_countdownTimer.setInterval(1000);
    connect(&m_countdownTimer, &QTimer::timeout,
            this, &OutputStageModel::onCountdownTick);

    if (m_client) {
        connect(m_client, &DaemonClient::connectionChanged,
                this, &OutputStageModel::onConnectionChanged);
        connect(m_client, &DaemonClient::eventReceived,
                this, &OutputStageModel::onDaemonEvent);
    }

    if (m_frontendState) {
        connect(m_frontendState, &FrontendState::outputsSnapshotReceived,
                this, &OutputStageModel::onOutputsSnapshot);
        connect(m_frontendState, &FrontendState::engineInfoChanged,
                this, &OutputStageModel::onBackendStateChanged);
        connect(m_frontendState, &FrontendState::runtimeChanged,
                this, &OutputStageModel::onBackendStateChanged);
        connect(m_frontendState, &FrontendState::rotationChanged,
                this, &OutputStageModel::onExternalStateChanged);
    }

    if (m_daemonState) {
        connect(m_daemonState, &DaemonState::engineChanged,
                this, &OutputStageModel::onBackendStateChanged);
        connect(m_daemonState, &DaemonState::currentPathChanged,
                this, &OutputStageModel::onExternalStateChanged);
        connect(m_daemonState, &DaemonState::modeChanged,
                this, &OutputStageModel::onExternalStateChanged);
        connect(m_daemonState, &DaemonState::nextSwitchSecsChanged,
                this, &OutputStageModel::onExternalStateChanged);
        connect(m_daemonState, &DaemonState::vramDegradedChanged,
                this, &OutputStageModel::onExternalStateChanged);
    }

    if (m_configManager) {
        connect(m_configManager, &ConfigManager::documentChanged,
                this, &OutputStageModel::onConfigChanged);
        connect(m_configManager, &ConfigManager::multiOutputChanged,
                this, &OutputStageModel::onConfigChanged);
    }

    if (m_client && m_client->isConnected())
        onConnectionChanged(true);
}

// ============================================================================
// QAbstractListModel 接口
// ============================================================================

int OutputStageModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_items.size();
}

QVariant OutputStageModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= m_items.size())
        return {};

    const auto &item = m_items.at(index.row());
    switch (role) {
    case NameRole:              return item.name;
    case DescriptionRole:       return item.description;
    case LogicalXRole:          return item.logicalX;
    case LogicalYRole:          return item.logicalY;
    case LogicalWidthRole:      return item.effectiveWidth();
    case LogicalHeightRole:     return item.effectiveHeight();
    case HasPositionRole:       return item.hasPosition;
    case PhysicalWidthRole:     return item.physicalWidth > 0 ? item.physicalWidth : item.effectiveWidth();
    case PhysicalHeightRole:    return item.physicalHeight > 0 ? item.physicalHeight : item.effectiveHeight();
    case RefreshHzRole:         return item.refreshHz();
    case TransformRole:         return item.transform;
    case OrientationRole:       return item.orientation();
    case NativeSelectableRole:  return item.nativeSelectable;
    case IsPrimaryRole:         return item.isPrimary;
    case IsConnectedRole:       return item.isConnected;
    case ModeRole:              return item.mode;
    case CurrentPathRole:       return item.currentPath;
    case CurrentTitleRole:      return item.currentTitle();
    case CurrentFilenameRole:   return item.currentFilename();
    case PhaseRole:             return item.phase;
    case DecoderRole:           return item.decoder;
    case RequestedDecodeRole:   return item.requestedDecode;
    case FallbackReasonRole:    return item.fallbackReason;
    case LastErrorRole:         return item.lastError;
    case StatisticsRole:        return item.statistics;
    case RotationIntervalRole:  return item.rotationIntervalSecs;
    case PausedRole:            return item.paused;
    case SavedIntervalRole:     return item.savedIntervalSecs;
    case NextSwitchSecsRole:    return item.nextSwitchSecs;
    case CanGoBackRole:         return item.canGoBack;
    case CanGoForwardRole:      return item.canGoForward;
    case VramDegradedRole:      return item.vramDegraded;
    case BusyRole:              return item.busy;
    case EffectiveFitRole:      return effectiveFitFor(item.name);
    case FitOverrideRole:       return overrideValueFor(item.name, QStringLiteral("fit"));
    case DecodeOverrideRole:    return overrideValueFor(item.name, QStringLiteral("decode"));
    case ModeOverrideRole:      return overrideValueFor(item.name, QStringLiteral("mode"));
    }
    return {};
}

QHash<int, QByteArray> OutputStageModel::roleNames() const
{
    return {
        {NameRole,              "outputName"},
        {DescriptionRole,       "outputDescription"},
        {LogicalXRole,          "outputX"},
        {LogicalYRole,          "outputY"},
        {LogicalWidthRole,      "outputWidth"},
        {LogicalHeightRole,     "outputHeight"},
        {HasPositionRole,       "outputHasPosition"},
        {PhysicalWidthRole,     "outputPhysicalWidth"},
        {PhysicalHeightRole,    "outputPhysicalHeight"},
        {RefreshHzRole,         "outputRefreshHz"},
        {TransformRole,         "outputTransform"},
        {OrientationRole,       "outputOrientation"},
        {NativeSelectableRole,  "outputNativeSelectable"},
        {IsPrimaryRole,         "outputIsPrimary"},
        {IsConnectedRole,       "outputConnected"},
        {ModeRole,              "outputMode"},
        {CurrentPathRole,       "outputCurrentPath"},
        {CurrentTitleRole,      "outputCurrentTitle"},
        {CurrentFilenameRole,   "outputCurrentFilename"},
        {PhaseRole,             "outputPhase"},
        {DecoderRole,           "outputDecoder"},
        {RequestedDecodeRole,   "outputRequestedDecode"},
        {FallbackReasonRole,    "outputFallbackReason"},
        {LastErrorRole,         "outputLastError"},
        {StatisticsRole,        "outputStatistics"},
        {RotationIntervalRole,  "outputRotationInterval"},
        {PausedRole,            "outputPaused"},
        {SavedIntervalRole,     "outputSavedInterval"},
        {NextSwitchSecsRole,    "outputNextSwitchSecs"},
        {CanGoBackRole,         "outputCanGoBack"},
        {CanGoForwardRole,      "outputCanGoForward"},
        {VramDegradedRole,      "outputVramDegraded"},
        {BusyRole,              "outputBusy"},
        {EffectiveFitRole,      "outputEffectiveFit"},
        {FitOverrideRole,       "outputFitOverride"},
        {DecodeOverrideRole,    "outputDecodeOverride"},
        {ModeOverrideRole,      "outputModeOverride"},
    };
}

// ============================================================================
// 属性与查询
// ============================================================================

void OutputStageModel::setSelectedOutput(const QString &output)
{
    if (output.isEmpty() || m_selectedOutput == output)
        return;
    if (indexOfOutput(output) < 0 && !m_items.isEmpty())
        return;
    m_selectedOutput = output;
    emit selectedOutputChanged();
    emit selectedItemChanged();
}

void OutputStageModel::selectOutput(const QString &output)
{
    setSelectedOutput(output);
}

QVariantMap OutputStageModel::selectedItem() const
{
    const int idx = indexOfOutput(m_selectedOutput);
    if (idx >= 0)
        return itemToVariantMap(m_items.at(idx));
    if (!m_items.isEmpty())
        return itemToVariantMap(m_items.first());
    return {};
}

QVariantMap OutputStageModel::outputInfo(const QString &output) const
{
    const int idx = indexOfOutput(output);
    return idx >= 0 ? itemToVariantMap(m_items.at(idx)) : QVariantMap{};
}

QStringList OutputStageModel::outputNames() const
{
    QStringList names;
    names.reserve(m_items.size());
    for (const auto &item : m_items)
        names.append(item.name);
    return names;
}

QVariantMap OutputStageModel::itemToVariantMap(const OutputItem &item) const
{
    return {
        {QStringLiteral("name"),             item.name},
        {QStringLiteral("description"),      item.description},
        {QStringLiteral("x"),                item.logicalX},
        {QStringLiteral("y"),                item.logicalY},
        {QStringLiteral("width"),            item.effectiveWidth()},
        {QStringLiteral("height"),           item.effectiveHeight()},
        {QStringLiteral("hasPosition"),      item.hasPosition},
        {QStringLiteral("physicalWidth"),    item.physicalWidth > 0 ? item.physicalWidth : item.effectiveWidth()},
        {QStringLiteral("physicalHeight"),   item.physicalHeight > 0 ? item.physicalHeight : item.effectiveHeight()},
        {QStringLiteral("refreshHz"),        item.refreshHz()},
        {QStringLiteral("transform"),        item.transform},
        {QStringLiteral("orientation"),      item.orientation()},
        {QStringLiteral("nativeSelectable"), item.nativeSelectable},
        {QStringLiteral("isPrimary"),        item.isPrimary},
        {QStringLiteral("connected"),        item.isConnected},
        {QStringLiteral("mode"),             item.mode},
        {QStringLiteral("currentPath"),      item.currentPath},
        {QStringLiteral("currentTitle"),     item.currentTitle()},
        {QStringLiteral("currentFilename"),  item.currentFilename()},
        {QStringLiteral("phase"),            item.phase},
        {QStringLiteral("decoder"),          item.decoder},
        {QStringLiteral("requestedDecode"),  item.requestedDecode},
        {QStringLiteral("fallbackReason"),   item.fallbackReason},
        {QStringLiteral("lastError"),        item.lastError},
        {QStringLiteral("statistics"),       item.statistics},
        {QStringLiteral("rotationInterval"), item.rotationIntervalSecs},
        {QStringLiteral("paused"),           item.paused},
        {QStringLiteral("savedInterval"),    item.savedIntervalSecs},
        {QStringLiteral("nextSwitchSecs"),   item.nextSwitchSecs},
        {QStringLiteral("canGoBack"),        item.canGoBack},
        {QStringLiteral("canGoForward"),     item.canGoForward},
        {QStringLiteral("vramDegraded"),     item.vramDegraded},
        {QStringLiteral("busy"),             item.busy},
        {QStringLiteral("effectiveFit"),     effectiveFitFor(item.name)},
        {QStringLiteral("fitOverride"),      overrideValueFor(item.name, QStringLiteral("fit"))},
        {QStringLiteral("decodeOverride"),   overrideValueFor(item.name, QStringLiteral("decode"))},
        {QStringLiteral("modeOverride"),     overrideValueFor(item.name, QStringLiteral("mode"))},
    };
}

// ============================================================================
// 刷新与事件响应
// ============================================================================

void OutputStageModel::refresh()
{
    if (!m_client || !m_client->isConnected())
        return;

    m_loading = true;
    emit loadingChanged();

    if (m_frontendState) {
        m_frontendState->refreshOutputs();
        m_frontendState->refreshEngine();
        m_frontendState->refreshRotation();
    }
    if (m_multiOutputCapable && !m_items.isEmpty())
        queryAllPlaybacks();
}

void OutputStageModel::refreshOutput(const QString &output)
{
    if (!m_client || !m_client->isConnected() || output.isEmpty())
        return;

    if (!m_multiOutputCapable) {
        if (m_daemonState)
            m_daemonState->refresh();
        if (m_frontendState)
            m_frontendState->refreshRotation();
        return;
    }
    queryOutputPlayback(output);
}

void OutputStageModel::onConnectionChanged(bool connected)
{
    ++m_epoch;
    m_refreshCoalesceTimer.stop();
    m_pendingRefreshOutputs.clear();
    m_pendingRefreshAll = false;

    if (!connected) {
        m_countdownTimer.stop();
        if (m_batchBusy) {
            m_batchBusy = false;
            emit batchBusyChanged();
        }
        if (m_loading) {
            m_loading = false;
            emit loadingChanged();
        }
        for (int i = 0; i < m_items.size(); ++i)
            m_items[i].busy = false;
        if (!m_items.isEmpty()) {
            emit dataChanged(index(0), index(m_items.size() - 1), {BusyRole});
            emit selectedItemChanged();
        }
        return;
    }

    m_countdownTimer.start();
    evaluateBackendCapability();
}

void OutputStageModel::onOutputsSnapshot(const QJsonObject &snapshot)
{
    m_lastOutputsSnapshot = snapshot;
    m_hasOutputsSnapshot = true;

    const QString err = snapshot.value(QStringLiteral("error")).toString();
    if (m_error != err) {
        m_error = err;
        emit errorChanged();
    }

    if (m_loading) {
        m_loading = false;
        emit loadingChanged();
    }

    evaluateBackendCapability();
    rebuildModelFromSnapshot();
}

void OutputStageModel::onDaemonEvent(const Daemon::DaemonEvent &event)
{
    switch (event.type) {
    case Daemon::EventType::OutputChanged: {
        const auto data = event.asOutputChanged();
        if (data.reason == QLatin1String("connected")
            || data.reason == QLatin1String("disconnected")
            || data.reason == QLatin1String("hotplug")
            || (!data.output.isEmpty() && indexOfOutput(data.output) < 0)) {
            if (m_frontendState)
                m_frontendState->refreshOutputs();
            return;
        }
        if (data.output.isEmpty()) {
            m_pendingRefreshAll = true;
            m_refreshCoalesceTimer.start();
        } else {
            scheduleOutputRefresh(data.output);
        }
        break;
    }
    case Daemon::EventType::WallpaperChanged: {
        if (!m_multiOutputCapable) {
            syncExternalFallbackItem();
        } else if (!m_primaryOutput.isEmpty()) {
            scheduleOutputRefresh(m_primaryOutput);
        } else {
            m_pendingRefreshAll = true;
            m_refreshCoalesceTimer.start();
        }
        break;
    }
    case Daemon::EventType::VramChanged: {
        m_pendingRefreshAll = true;
        m_refreshCoalesceTimer.start();
        break;
    }
    case Daemon::EventType::ConfigChanged: {
        onConfigChanged();
        break;
    }
    default:
        break;
    }
}

void OutputStageModel::onBackendStateChanged()
{
    const bool prevMulti = m_multiOutputCapable;
    evaluateBackendCapability();
    if (prevMulti != m_multiOutputCapable && m_hasOutputsSnapshot)
        rebuildModelFromSnapshot();
    else if (!m_multiOutputCapable)
        syncExternalFallbackItem();
}

void OutputStageModel::onConfigChanged()
{
    const bool prevMulti = m_multiOutputCapable;
    evaluateBackendCapability();

    if (prevMulti != m_multiOutputCapable && m_hasOutputsSnapshot) {
        rebuildModelFromSnapshot();
        return;
    }

    updatePrimaryFlags();

    if (!m_items.isEmpty()) {
        emit dataChanged(index(0), index(m_items.size() - 1), {
            IsPrimaryRole, EffectiveFitRole, FitOverrideRole, DecodeOverrideRole, ModeOverrideRole
        });
        emit selectedItemChanged();
    }

    if (m_multiOutputCapable && m_client && m_client->isConnected() && !m_items.isEmpty()) {
        m_pendingRefreshAll = true;
        m_refreshCoalesceTimer.start();
    }
}

void OutputStageModel::onExternalStateChanged()
{
    if (!m_multiOutputCapable)
        syncExternalFallbackItem();
}

void OutputStageModel::onCountdownTick()
{
    if (!m_client || !m_client->isConnected() || m_items.isEmpty())
        return;

    bool selectedUpdated = false;
    for (int i = 0; i < m_items.size(); ++i) {
        auto &item = m_items[i];
        if (!item.paused && item.nextSwitchSecs > 0) {
            item.nextSwitchSecs -= 1;
            const QModelIndex idx = index(i);
            emit dataChanged(idx, idx, {NextSwitchSecsRole});
            if (item.name == m_selectedOutput)
                selectedUpdated = true;
        }
    }
    if (selectedUpdated)
        emit selectedItemChanged();
}

void OutputStageModel::scheduleOutputRefresh(const QString &output)
{
    if (output.isEmpty())
        return;
    m_pendingRefreshOutputs.insert(output);
    m_refreshCoalesceTimer.start();
}

void OutputStageModel::flushPendingRefreshes()
{
    if (!m_client || !m_client->isConnected())
        return;

    if (!m_multiOutputCapable) {
        m_pendingRefreshAll = false;
        m_pendingRefreshOutputs.clear();
        syncExternalFallbackItem();
        return;
    }

    if (m_pendingRefreshAll) {
        m_pendingRefreshAll = false;
        m_pendingRefreshOutputs.clear();
        queryAllPlaybacks();
        return;
    }

    const QSet<QString> batch = m_pendingRefreshOutputs;
    m_pendingRefreshOutputs.clear();
    for (const QString &output : batch)
        queryOutputPlayback(output);
}

// ============================================================================
// 后端模式判定与模型构建
// ============================================================================

void OutputStageModel::evaluateBackendCapability()
{
    QString videoBackend;
    QString imageBackend;
    QString activeBackend;

    if (m_frontendState) {
        const auto info = m_frontendState->engineInfo();
        videoBackend = info.value(QStringLiteral("configured_video")).toString();
        imageBackend = info.value(QStringLiteral("configured_image")).toString();
        activeBackend = info.value(QStringLiteral("active_backend")).toString();
    }

    if (m_configManager) {
        if (videoBackend.isEmpty())
            videoBackend = m_configManager->value(QStringLiteral("video_engine.backend")).toString();
        if (imageBackend.isEmpty())
            imageBackend = m_configManager->value(QStringLiteral("image_engine.backend")).toString();
    }

    if (activeBackend.isEmpty() && m_daemonState)
        activeBackend = m_daemonState->engine();

    const bool explicitExternal =
        (!activeBackend.isEmpty()
         && activeBackend != QLatin1String("native")
         && activeBackend != QLatin1String("none"))
        || (!videoBackend.isEmpty() && !imageBackend.isEmpty()
            && videoBackend != QLatin1String("native")
            && imageBackend != QLatin1String("native"));

    const bool multiCapable = !explicitExternal;

    if (m_externalBackendActive != explicitExternal || m_multiOutputCapable != multiCapable) {
        m_externalBackendActive = explicitExternal;
        m_multiOutputCapable = multiCapable;
        emit backendModeChanged();
    }
}

void OutputStageModel::rebuildModelFromSnapshot()
{
    // 保存已有播放状态，避免热更新/刷新时缩略图与状态闪烁
    QHash<QString, OutputItem> previousByName;
    for (const auto &item : std::as_const(m_items))
        previousByName.insert(item.name, item);

    QVector<OutputItem> discovered;
    const auto arr = m_lastOutputsSnapshot.value(QStringLiteral("outputs")).toArray();
    for (const auto &val : arr) {
        const auto obj = val.toObject();
        const QString name = obj.value(QStringLiteral("name")).toString();
        if (name.isEmpty())
            continue;

        OutputItem item = previousByName.value(name);
        item.name = name;
        item.description = obj.value(QStringLiteral("description")).toString();
        item.physicalWidth = obj.value(QStringLiteral("width")).toInt();
        item.physicalHeight = obj.value(QStringLiteral("height")).toInt();
        item.refreshMillihz = obj.value(QStringLiteral("refresh_millihz")).toInt();
        item.integerScale = qMax(1, obj.value(QStringLiteral("integer_scale")).toInt(1));
        item.transform = obj.value(QStringLiteral("transform")).toInt();
        item.nativeSelectable = obj.value(QStringLiteral("native_selectable")).toBool(true);
        item.isConnected = true;

        const bool hasX = obj.contains(QStringLiteral("x")) && !obj.value(QStringLiteral("x")).isNull();
        const bool hasY = obj.contains(QStringLiteral("y")) && !obj.value(QStringLiteral("y")).isNull();
        const bool hasLw = obj.contains(QStringLiteral("logical_width")) && !obj.value(QStringLiteral("logical_width")).isNull();
        const bool hasLh = obj.contains(QStringLiteral("logical_height")) && !obj.value(QStringLiteral("logical_height")).isNull();

        if (hasX && hasY) {
            item.logicalX = obj.value(QStringLiteral("x")).toInt();
            item.logicalY = obj.value(QStringLiteral("y")).toInt();
            item.hasPosition = true;
        }
        if (hasLw && hasLh) {
            item.logicalWidth = obj.value(QStringLiteral("logical_width")).toInt();
            item.logicalHeight = obj.value(QStringLiteral("logical_height")).toInt();
        }

        // 若 daemon 未返回逻辑坐标（旧 daemon / 无 xdg-output），退回 Qt QScreen 几何
        if (!item.hasPosition || item.logicalWidth <= 0 || item.logicalHeight <= 0) {
            if (QScreen *screen = findQtScreenByName(name)) {
                const QRect geo = screen->geometry();
                if (!item.hasPosition) {
                    item.logicalX = geo.x();
                    item.logicalY = geo.y();
                    item.hasPosition = true;
                }
                if (item.logicalWidth <= 0 || item.logicalHeight <= 0) {
                    item.logicalWidth = geo.width();
                    item.logicalHeight = geo.height();
                }
            }
        }

        discovered.append(item);
    }

    const int detected = discovered.size();
    if (m_detectedMonitorCount != detected) {
        m_detectedMonitorCount = detected;
        emit detectedMonitorCountChanged();
    }

    QVector<OutputItem> nextItems;
    if (!m_multiOutputCapable) {
        // 外部后端（mpvpaper / awww）：统一单舞台卡片
        OutputItem unified;
        if (!discovered.isEmpty()) {
            const QString configuredPrimary = m_configManager ? m_configManager->multiOutputPrimary() : QString();
            int matchIdx = 0;
            for (int i = 0; i < discovered.size(); ++i) {
                if (!configuredPrimary.isEmpty() && discovered[i].name == configuredPrimary) {
                    matchIdx = i;
                    break;
                }
            }
            unified = discovered.at(matchIdx);
        } else {
            unified.name = QStringLiteral("Desktop");
            unified.description = tr("统一桌面输出");
            unified.logicalWidth = 1920;
            unified.logicalHeight = 1080;
            unified.physicalWidth = 1920;
            unified.physicalHeight = 1080;
        }
        unified.isPrimary = true;
        unified.nativeSelectable = false;
        nextItems.append(unified);
    } else {
        nextItems = discovered;
    }

    beginResetModel();
    m_items = nextItems;
    updatePrimaryFlags();
    endResetModel();

    emit countChanged();

    // 确保 selectedOutput 有效
    if (indexOfOutput(m_selectedOutput) < 0) {
        const QString fallback = !m_primaryOutput.isEmpty()
            ? m_primaryOutput
            : (!m_items.isEmpty() ? m_items.first().name : QString());
        if (m_selectedOutput != fallback) {
            m_selectedOutput = fallback;
            emit selectedOutputChanged();
        }
    }

    if (!m_multiOutputCapable) {
        syncExternalFallbackItem();
    } else {
        syncWallpaperActiveOutputs();
        queryAllPlaybacks();
    }

    emit selectedItemChanged();
}

void OutputStageModel::syncExternalFallbackItem()
{
    if (m_multiOutputCapable || m_items.isEmpty() || !m_daemonState)
        return;

    auto &item = m_items[0];
    item.mode = m_daemonState->mode();
    item.currentPath = m_daemonState->currentPath();
    item.phase = item.currentPath.isEmpty() ? QStringLiteral("idle") : QStringLiteral("running");
    item.nextSwitchSecs = m_daemonState->nextSwitchSecs();
    item.vramDegraded = m_daemonState->vramDegraded();
    item.canGoBack = true;
    item.canGoForward = true;
    if (m_frontendState)
        item.paused = m_frontendState->rotationPaused();
    if (m_configManager)
        item.rotationIntervalSecs = defaultIntervalForMode(item.mode);

    const QModelIndex idx = index(0);
    emit dataChanged(idx, idx);
    emit selectedItemChanged();
    updateVramFlag();
    syncWallpaperActiveOutputs();
}

void OutputStageModel::queryAllPlaybacks()
{
    if (!m_client || !m_client->isConnected() || !m_multiOutputCapable)
        return;

    for (const auto &item : std::as_const(m_items)) {
        if (item.nativeSelectable && !item.name.isEmpty())
            queryOutputPlayback(item.name);
    }
}

void OutputStageModel::queryOutputPlayback(const QString &output)
{
    if (!m_client || !m_client->isConnected() || output.isEmpty())
        return;

    const quint64 epoch = m_epoch;
    m_client->getOutputPlayback(output, [this, epoch, output](const Daemon::Response &r) {
        if (epoch != m_epoch)
            return;

        if (r.type == Daemon::ResponseType::OutputPlayback) {
            applyOutputPlayback(output, r.payload);
            return;
        }

        if (r.type == Daemon::ResponseType::Error) {
            const auto err = r.asError();
            // 未激活的副屏可能返回 NotFound，视为空闲槽位而非异常弹窗
            if (err.code == Daemon::ErrorCode::NotFound) {
                const int idx = indexOfOutput(output);
                if (idx >= 0) {
                    m_items[idx].phase = QStringLiteral("idle");
                    m_items[idx].playbackLoaded = true;
                    const QModelIndex modelIdx = index(idx);
                    emit dataChanged(modelIdx, modelIdx, {PhaseRole});
                    if (output == m_selectedOutput)
                        emit selectedItemChanged();
                }
            } else {
                qWarning() << "[OutputStageModel] GetOutputPlayback failed for" << output << ":" << err.message;
            }
        }
    });
}

void OutputStageModel::applyOutputPlayback(const QString &output, const QJsonObject &payload)
{
    const int idx = indexOfOutput(output);
    if (idx < 0)
        return;

    auto &item = m_items[idx];
    const quint64 rev = static_cast<quint64>(payload.value(QStringLiteral("revision")).toDouble());
    if (item.playbackLoaded && rev > 0 && rev < item.revision)
        return;

    item.revision = rev;
    item.playbackLoaded = true;
    item.phase = payload.value(QStringLiteral("phase")).toString(QStringLiteral("idle"));
    item.currentPath = payload.value(QStringLiteral("current")).toString();

    const QString media = payload.value(QStringLiteral("media")).toString();
    if (!media.isEmpty())
        item.mode = media;

    item.decoder = payload.value(QStringLiteral("decoder")).toString();
    item.requestedDecode = payload.value(QStringLiteral("requested_decode")).toString();
    item.fallbackReason = payload.value(QStringLiteral("fallback_reason")).toString();
    item.lastError = payload.value(QStringLiteral("last_error")).toString();
    item.statistics = payload.value(QStringLiteral("statistics")).toObject().toVariantMap();

    item.rotationIntervalSecs = payload.value(QStringLiteral("rotation_interval_secs")).toInt();
    item.paused = payload.value(QStringLiteral("paused")).toBool();
    item.savedIntervalSecs = payload.value(QStringLiteral("saved_interval_secs")).toInt();
    item.nextSwitchSecs = payload.value(QStringLiteral("next_switch_secs")).isNull()
        ? -1
        : payload.value(QStringLiteral("next_switch_secs")).toInt(-1);
    item.canGoBack = payload.value(QStringLiteral("can_go_back")).toBool();
    item.canGoForward = payload.value(QStringLiteral("can_go_forward")).toBool();
    item.vramDegraded = payload.value(QStringLiteral("vram_degraded")).toBool();

    if (item.rotationIntervalSecs > 0)
        m_lastIntervals.insert(output, item.rotationIntervalSecs);
    else if (item.savedIntervalSecs > 0)
        m_lastIntervals.insert(output, item.savedIntervalSecs);

    const QModelIndex modelIdx = index(idx);
    emit dataChanged(modelIdx, modelIdx);
    if (output == m_selectedOutput)
        emit selectedItemChanged();

    updateVramFlag();
    syncWallpaperActiveOutputs();
}

void OutputStageModel::updatePrimaryFlags()
{
    QString targetPrimary = m_configManager ? m_configManager->multiOutputPrimary() : QString();
    if (!targetPrimary.isEmpty() && indexOfOutput(targetPrimary) < 0)
        targetPrimary.clear();

    if (targetPrimary.isEmpty() && m_frontendState) {
        const QString runtimeOut = m_frontendState->runtime().value(QStringLiteral("output")).toString();
        if (!runtimeOut.isEmpty() && indexOfOutput(runtimeOut) >= 0)
            targetPrimary = runtimeOut;
    }

    if (targetPrimary.isEmpty() && !m_items.isEmpty())
        targetPrimary = m_items.first().name;

    for (auto &item : m_items)
        item.isPrimary = (!targetPrimary.isEmpty() && item.name == targetPrimary);

    if (m_primaryOutput != targetPrimary) {
        m_primaryOutput = targetPrimary;
        emit primaryOutputChanged();
    }
}

void OutputStageModel::updateVramFlag()
{
    bool any = false;
    for (const auto &item : std::as_const(m_items)) {
        if (item.vramDegraded) {
            any = true;
            break;
        }
    }
    if (m_hasAnyVramDegraded != any) {
        m_hasAnyVramDegraded = any;
        emit hasAnyVramDegradedChanged();
    }
}

void OutputStageModel::syncWallpaperActiveOutputs()
{
    if (!m_wallpaperModel)
        return;

    QHash<QString, QStringList> map;
    for (const auto &item : std::as_const(m_items)) {
        if (!item.currentPath.isEmpty())
            map[item.currentPath].append(item.name);
    }
    m_wallpaperModel->setActiveOutputMap(map);
}

void OutputStageModel::setOutputBusy(const QString &output, bool busy)
{
    const int idx = indexOfOutput(output);
    if (idx < 0 || m_items[idx].busy == busy)
        return;

    m_items[idx].busy = busy;
    const QModelIndex modelIdx = index(idx);
    emit dataChanged(modelIdx, modelIdx, {BusyRole});
    if (output == m_selectedOutput)
        emit selectedItemChanged();
}

int OutputStageModel::indexOfOutput(const QString &output) const
{
    if (output.isEmpty())
        return -1;
    for (int i = 0; i < m_items.size(); ++i) {
        if (m_items.at(i).name == output)
            return i;
    }
    return -1;
}

QString OutputStageModel::overrideValueFor(const QString &output, const QString &key) const
{
    if (!m_configManager || output.isEmpty())
        return {};
    return m_configManager->outputOverride(output).value(key).toString();
}

QString OutputStageModel::effectiveFitFor(const QString &output) const
{
    const QString overrideVal = overrideValueFor(output, QStringLiteral("fit"));
    if (!overrideVal.isEmpty())
        return overrideVal;
    if (m_configManager) {
        const int idx = indexOfOutput(output);
        const QString mode = idx >= 0 ? m_items.at(idx).mode : QStringLiteral("Video");
        const QString key = (mode == QLatin1String("Image"))
            ? QStringLiteral("image_engine.fit")
            : QStringLiteral("video_engine.fit");
        return m_configManager->value(key, QStringLiteral("crop")).toString();
    }
    return QStringLiteral("crop");
}

int OutputStageModel::defaultIntervalForMode(const QString &mode) const
{
    if (!m_configManager)
        return 600;
    const int interval = (mode == QLatin1String("Image"))
        ? m_configManager->imageInterval()
        : m_configManager->videoInterval();
    return interval > 0 ? interval : 600;
}

// ============================================================================
// 单屏与全局控制命令
// ============================================================================

void OutputStageModel::setOutputWallpaper(const QString &output, const QString &path)
{
    if (!m_client || !m_client->isConnected() || path.isEmpty())
        return;

    const QString target = output.isEmpty() ? m_selectedOutput : output;
    setOutputBusy(target, true);
    const quint64 epoch = m_epoch;

    auto onDone = [this, epoch, target](const Daemon::Response &r) {
        if (epoch != m_epoch)
            return;
        setOutputBusy(target, false);
        if (r.type == Daemon::ResponseType::Error) {
            const auto err = r.asError();
            emit operationError(err.message);
            emit toastMessage(err.message, true);
            return;
        }
        refreshOutput(target);
        if (m_daemonState)
            m_daemonState->refresh();
    };

    if (!m_multiOutputCapable)
        m_client->setWallpaper(path, onDone);
    else
        m_client->setOutputWallpaper(target, path, onDone);
}

void OutputStageModel::setOutputMode(const QString &output, const QString &mode)
{
    if (!m_client || !m_client->isConnected() || mode.isEmpty())
        return;

    const QString target = output.isEmpty() ? m_selectedOutput : output;
    const auto wallMode = Daemon::wallModeFromString(mode);
    setOutputBusy(target, true);
    const quint64 epoch = m_epoch;

    auto onDone = [this, epoch, target](const Daemon::Response &r) {
        if (epoch != m_epoch)
            return;
        setOutputBusy(target, false);
        if (r.type == Daemon::ResponseType::Error) {
            const auto err = r.asError();
            emit operationError(err.message);
            emit toastMessage(err.message, true);
            return;
        }
        refreshOutput(target);
        if (m_daemonState)
            m_daemonState->refresh();
    };

    if (!m_multiOutputCapable)
        m_client->setMode(wallMode, onDone);
    else
        m_client->setOutputMode(target, wallMode, onDone);
}

void OutputStageModel::nextOutput(const QString &output)
{
    if (!m_client || !m_client->isConnected())
        return;

    const QString target = output.isEmpty() ? m_selectedOutput : output;
    setOutputBusy(target, true);
    const quint64 epoch = m_epoch;

    auto onDone = [this, epoch, target](const Daemon::Response &r) {
        if (epoch != m_epoch)
            return;
        setOutputBusy(target, false);
        if (r.type == Daemon::ResponseType::Error) {
            const auto err = r.asError();
            emit operationError(err.message);
            emit toastMessage(err.message, true);
            return;
        }
        refreshOutput(target);
        if (m_daemonState)
            m_daemonState->refresh();
    };

    if (!m_multiOutputCapable)
        m_client->next(onDone);
    else
        m_client->nextOutputWallpaper(target, onDone);
}

void OutputStageModel::prevOutput(const QString &output)
{
    if (!m_client || !m_client->isConnected())
        return;

    const QString target = output.isEmpty() ? m_selectedOutput : output;
    setOutputBusy(target, true);
    const quint64 epoch = m_epoch;

    auto onDone = [this, epoch, target](const Daemon::Response &r) {
        if (epoch != m_epoch)
            return;
        setOutputBusy(target, false);
        if (r.type == Daemon::ResponseType::Error) {
            const auto err = r.asError();
            emit operationError(err.message);
            emit toastMessage(err.message, true);
            return;
        }
        refreshOutput(target);
        if (m_daemonState)
            m_daemonState->refresh();
    };

    if (!m_multiOutputCapable)
        m_client->prev(onDone);
    else
        m_client->prevOutputWallpaper(target, onDone);
}

void OutputStageModel::setOutputRotation(const QString &output, int intervalSecs)
{
    if (!m_client || !m_client->isConnected())
        return;

    const QString target = output.isEmpty() ? m_selectedOutput : output;
    const int clamped = qMax(0, intervalSecs);
    if (clamped > 0)
        m_lastIntervals.insert(target, clamped);

    if (!m_multiOutputCapable) {
        if (m_configManager && m_daemonState) {
            if (m_daemonState->mode() == QLatin1String("Image"))
                m_configManager->setImageInterval(clamped);
            else
                m_configManager->setVideoInterval(clamped);
        }
        return;
    }

    const quint64 epoch = m_epoch;
    m_client->setOutputRotation(target, clamped, [this, epoch, target](const Daemon::Response &r) {
        if (epoch != m_epoch)
            return;
        if (r.type == Daemon::ResponseType::Error) {
            const auto err = r.asError();
            emit operationError(err.message);
            emit toastMessage(err.message, true);
            return;
        }
        refreshOutput(target);
        if (m_frontendState)
            m_frontendState->refreshRotation();
    });
}

void OutputStageModel::toggleOutputPause(const QString &output)
{
    if (!m_client || !m_client->isConnected())
        return;

    if (!m_multiOutputCapable) {
        if (m_frontendState)
            m_frontendState->toggleRotation();
        return;
    }

    const QString target = output.isEmpty() ? m_selectedOutput : output;
    const int idx = indexOfOutput(target);
    if (idx < 0)
        return;

    const auto &item = m_items.at(idx);
    const bool currentlyPaused = item.paused || item.rotationIntervalSecs <= 0;
    const quint64 epoch = m_epoch;

    if (currentlyPaused) {
        if (item.isPrimary && item.savedIntervalSecs > 0) {
            m_client->resumeRotation([this, epoch, target](const Daemon::Response &r) {
                if (epoch != m_epoch)
                    return;
                if (r.type == Daemon::ResponseType::Error) {
                    const auto err = r.asError();
                    emit operationError(err.message);
                    emit toastMessage(err.message, true);
                    return;
                }
                refreshOutput(target);
                if (m_frontendState)
                    m_frontendState->refreshRotation();
            });
        } else {
            const int resumeSecs = item.savedIntervalSecs > 0
                ? item.savedIntervalSecs
                : m_lastIntervals.value(target, defaultIntervalForMode(item.mode));
            setOutputRotation(target, resumeSecs > 0 ? resumeSecs : 600);
        }
    } else {
        if (item.rotationIntervalSecs > 0)
            m_lastIntervals.insert(target, item.rotationIntervalSecs);

        if (item.isPrimary) {
            m_client->pauseRotation([this, epoch, target](const Daemon::Response &r) {
                if (epoch != m_epoch)
                    return;
                if (r.type == Daemon::ResponseType::Error) {
                    const auto err = r.asError();
                    emit operationError(err.message);
                    emit toastMessage(err.message, true);
                    return;
                }
                refreshOutput(target);
                if (m_frontendState)
                    m_frontendState->refreshRotation();
            });
        } else {
            setOutputRotation(target, 0);
        }
    }
}

void OutputStageModel::stepAllOutputs(bool backwards)
{
    if (!m_client || !m_client->isConnected())
        return;

    if (!m_multiOutputCapable) {
        if (backwards)
            prevOutput(m_selectedOutput);
        else
            nextOutput(m_selectedOutput);
        return;
    }

    if (m_batchBusy)
        return;

    m_batchBusy = true;
    emit batchBusyChanged();
    for (int i = 0; i < m_items.size(); ++i)
        m_items[i].busy = true;
    if (!m_items.isEmpty()) {
        emit dataChanged(index(0), index(m_items.size() - 1), {BusyRole});
        emit selectedItemChanged();
    }

    const quint64 epoch = m_epoch;
    m_client->stepAllOutputs(backwards, [this, epoch](const Daemon::Response &r) {
        if (epoch != m_epoch)
            return;

        m_batchBusy = false;
        emit batchBusyChanged();
        for (int i = 0; i < m_items.size(); ++i)
            m_items[i].busy = false;
        if (!m_items.isEmpty()) {
            emit dataChanged(index(0), index(m_items.size() - 1), {BusyRole});
            emit selectedItemChanged();
        }

        if (r.type == Daemon::ResponseType::Error) {
            const auto err = r.asError();
            emit operationError(err.message);
            emit toastMessage(err.message, true);
            return;
        }

        if (r.type == Daemon::ResponseType::OutputBatch) {
            QStringList failures;
            const auto arr = r.rawPayload.toArray();
            for (const auto &val : arr) {
                const auto obj = val.toObject();
                if (!obj.value(QStringLiteral("success")).toBool(true)) {
                    const QString out = obj.value(QStringLiteral("output")).toString();
                    const QString err = obj.value(QStringLiteral("error")).toString();
                    failures.append(QStringLiteral("%1: %2").arg(out, err));
                }
            }
            if (!failures.isEmpty()) {
                const QString msg = failures.join(QStringLiteral("; "));
                emit operationError(msg);
                emit toastMessage(msg, true);
            }
        }

        queryAllPlaybacks();
        if (m_daemonState)
            m_daemonState->refresh();
    });
}

// ============================================================================
// 每屏持久化配置覆盖
// ============================================================================

void OutputStageModel::setPrimaryOutput(const QString &output)
{
    if (!m_configManager)
        return;
    m_configManager->setMultiOutputPrimary(output);
}

void OutputStageModel::setOutputFitOverride(const QString &output, const QString &fit)
{
    if (!m_configManager || output.isEmpty())
        return;
    m_configManager->setOutputOverride(output, QVariantMap{{QStringLiteral("fit"), fit}});
}

void OutputStageModel::setOutputDecodeOverride(const QString &output, const QString &decode)
{
    if (!m_configManager || output.isEmpty())
        return;
    m_configManager->setOutputOverride(output, QVariantMap{{QStringLiteral("decode"), decode}});
}

void OutputStageModel::setOutputModeOverride(const QString &output, const QString &mode)
{
    if (!m_configManager || output.isEmpty())
        return;
    m_configManager->setOutputOverride(output, QVariantMap{{QStringLiteral("mode"), mode}});
}

void OutputStageModel::switchToNativeMultiOutput()
{
    if (!m_configManager)
        return;
    m_configManager->setValue(QStringLiteral("video_engine.backend"), QStringLiteral("native"));
    m_configManager->setValue(QStringLiteral("image_engine.backend"), QStringLiteral("native"));
}
