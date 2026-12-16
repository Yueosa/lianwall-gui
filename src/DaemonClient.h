#pragma once

/// @file DaemonClient.h
/// @brief 异步 Unix Domain Socket 通信客户端
///
/// 基于 QLocalSocket，信号驱动，行分隔 JSON 协议。
/// 自动重连（指数退避）、请求-响应匹配、事件分发。

#include "DaemonTypes.h"

#include <QObject>
#include <QLocalSocket>
#include <QTimer>
#include <QQueue>
#include <QHash>
#include <QElapsedTimer>
#include <functional>

class DaemonClient : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool connected READ isConnected NOTIFY connectionChanged)

public:
    explicit DaemonClient(QObject *parent = nullptr, int requestTimeoutMs = 10000, QString daemonExecutable = QString());
    ~DaemonClient() override;

    /// 连接状态
    bool isConnected() const;

    /// 设置 socket 路径（默认 /tmp/lianwall.sock）
    void setSocketPath(const QString &path);

    // ========================================================================
    // 连接管理
    // ========================================================================

    /// 开始连接（自动重连）
    void connectToDaemon();

    /// 断开连接（停止重连）
    void disconnectFromDaemon();

    /// 设置自动重连开关
    void setAutoReconnect(bool enabled);

    /// 重置启动尝试标志（允许再次自动启动 daemon）
    void resetStartAttempt();

    /// 重置重连退避延迟
    void resetBackoff();

    /// 尝试启动 daemon 进程
    bool tryStartDaemon();

    // ========================================================================
    // Query 请求
    // ========================================================================

    /// 回调类型：响应到达时调用
    using ResponseCallback = std::function<void(const Daemon::Response &)>;

    void query(const QString &command, const QJsonObject &fields = {}, ResponseCallback cb = nullptr);
    void ping(ResponseCallback cb = nullptr);
    void getStatus(ResponseCallback cb = nullptr);
    void getSpace(std::optional<Daemon::WallMode> mode = std::nullopt,
                  ResponseCallback cb = nullptr);
    void getTimeInfo(ResponseCallback cb = nullptr);
    void getConfig(const QString &key = QString(), ResponseCallback cb = nullptr);
    void getRotationStatus(ResponseCallback cb = nullptr);
    void getOutputPlayback(const QString &output, ResponseCallback cb = nullptr);

    // ========================================================================
    // Command 请求
    // ========================================================================

    void next(ResponseCallback cb = nullptr);
    void prev(ResponseCallback cb = nullptr);
    void setWallpaper(const QString &path, ResponseCallback cb = nullptr);
    void setMode(Daemon::WallMode mode, ResponseCallback cb = nullptr);
    void setOutputWallpaper(const QString &output, const QString &path, ResponseCallback cb = nullptr);
    void setOutputMode(const QString &output, Daemon::WallMode mode, ResponseCallback cb = nullptr);
    void nextOutputWallpaper(const QString &output, ResponseCallback cb = nullptr);
    void prevOutputWallpaper(const QString &output, ResponseCallback cb = nullptr);
    void setOutputRotation(const QString &output, int intervalSecs, ResponseCallback cb = nullptr);
    void stepAllOutputs(bool backwards, ResponseCallback cb = nullptr);
    void vramOverride(const QString &action, ResponseCallback cb = nullptr);
    void lock(const QString &path, ResponseCallback cb = nullptr);
    void unlock(const QString &path, ResponseCallback cb = nullptr);
    void toggleLock(const QString &path, ResponseCallback cb = nullptr);
    void setConfig(const QString &key, const QJsonValue &value,
                   ResponseCallback cb = nullptr);
    void rescan(ResponseCallback cb = nullptr);
    void reloadConfig(ResponseCallback cb = nullptr);
    void shutdown(ResponseCallback cb = nullptr);
    void restartDaemon(ResponseCallback cb = nullptr);
    void pauseRotation(ResponseCallback cb = nullptr);
    void resumeRotation(ResponseCallback cb = nullptr);

    // ========================================================================
    // Subscribe
    // ========================================================================

    void subscribe(const QVector<Daemon::EventType> &events,
                   bool immediateSync = true,
                   ResponseCallback cb = nullptr);
    void unsubscribe(ResponseCallback cb = nullptr);

signals:
    /// 连接状态变化
    void connectionChanged(bool connected);

    /// 收到事件推送
    void eventReceived(const Daemon::DaemonEvent &event);

    /// 收到 immediate_sync 的初始 Status
    void initialEngineInfoReceived(const QJsonObject &info);
    void initialStatusReceived(const Daemon::StatusPayload &status);

    /// 连接错误
    void errorOccurred(const QString &message);

private slots:
    void onConnected();
    void onDisconnected();
    void onReadyRead();
    void onSocketError(QLocalSocket::LocalSocketError error);
    void tryReconnect();
    void checkRequestTimeouts();

private:
    /// 发送原始请求并注册回调
    void sendRequest(const QByteArray &data, ResponseCallback cb);

    /// 处理一行完整的 JSON 响应
    void processLine(const QByteArray &line);

    /// 生成下一个请求 id
    quint64 nextRequestId() { return ++m_nextRequestId; }

    QLocalSocket *m_socket = nullptr;
    QString m_socketPath;
    QString m_daemonExecutable;
    QByteArray m_readBuffer;

    // 重连
    QTimer *m_reconnectTimer = nullptr;
    int m_reconnectDelay = 1000;      // 当前重连延迟 (ms)
    static constexpr int kMinReconnectDelay  = 1000;   // 1s
    static constexpr int kMaxReconnectDelay  = 30000;  // 30s
    bool m_autoReconnect = false;

    // daemon 自动拉起
    bool m_restarting = false;
    bool m_daemonStartAttempted = false;  // 每次生命周期只尝试启动一次

    // 请求-响应匹配：按请求 id 精确匹配
    // daemon v3 会在响应顶层回带请求的 id 字段
    struct PendingRequest {
        ResponseCallback callback;
        qint64 deadline;
        bool immediateSync;
        Daemon::ResponseType expected = Daemon::ResponseType::Unknown;
        bool engineSync = false;
    };
    QHash<quint64, PendingRequest> m_pendingCallbacks;
    QElapsedTimer m_clock;
    QTimer *m_requestTimer = nullptr;
    int m_requestTimeoutMs;

    QHash<quint64, PendingRequest> takePendingRequests();
    void resetConnection(const QString &code, const QString &message);
    static void failRequests(const QHash<quint64, PendingRequest> &pending,
                             const QString &code, const QString &message);

    // id 插入顺序：供旧 daemon（响应不带 id）时 FIFO 兜底
    QQueue<quint64> m_pendingOrder;

    // 请求 id 计数器
    quint64 m_nextRequestId = 0;

    // 订阅后等待 immediate_sync 的 Status 响应
    int m_expectedStatusCount = 0;
    int m_expectedEngineCount = 0;
    qint64 m_syncDeadline = 0;
};
