#pragma once

/// @file WallpaperListModel.h
/// @brief 壁纸列表模型（QML 数据源）
///
/// 继承 QAbstractListModel，数据来自 GetSpace API。
/// 支持搜索过滤、锁定状态过滤，以及 lock/unlock 操作。
/// 懒加载：仅在 LibraryPage 激活时请求 GetSpace。

#include "DaemonTypes.h"

#include <QAbstractListModel>
#include <QSortFilterProxyModel>
#include <QSet>
#include <QString>
#include <QVector>

class DaemonClient;
class WallpaperController;

// ============================================================================
// WallpaperListModel — 原始数据模型
// ============================================================================

class WallpaperListModel : public QAbstractListModel
{
    Q_OBJECT

    /// 当前查询的模式
    Q_PROPERTY(bool metadataUnsupported READ metadataUnsupported NOTIFY metadataChanged)
    Q_PROPERTY(bool metadataAvailable READ metadataAvailable NOTIFY metadataChanged)
    Q_PROPERTY(QString metadataError READ metadataError NOTIFY metadataChanged)
    Q_PROPERTY(QStringList pendingFavorites READ pendingFavorites NOTIFY metadataChanged)
    Q_PROPERTY(QString mode READ mode NOTIFY modeChanged)

    /// 数据是否正在加载
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)

    /// 壁纸总数
    Q_PROPERTY(int count READ count NOTIFY countChanged)

    /// 缩略图刷新令牌（用于 QML cache-busting）
    Q_PROPERTY(int refreshToken READ refreshToken NOTIFY refreshTokenChanged)

public:
    enum Roles {
        PathRole = Qt::UserRole + 1,
        FilenameRole,
        AngleRole,
        LockedRole,
        InCooldownRole,
        IsCurrentRole,
        IndexRole,
        FavoriteRole, PlayCountRole, DisplaySecondsRole, AddedAtRole, LastUsedRole,
        OutsideScheduleRole, TimeConstraintsRole,
        ModifiedRole,
        IsVideoRole,          // 根据文件扩展名判断
        WidthRole,
        HeightRole,
        OrientationRole,
        ActiveOutputsRole,
    };

    explicit WallpaperListModel(DaemonClient *client, WallpaperController *controller, QObject *parent = nullptr);

    // --- QAbstractListModel 接口 ---
    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    // --- 属性 ---
    bool metadataUnsupported() const { return m_metadataUnsupported; }
    bool metadataAvailable() const { return m_metadataAvailable; }
    QString metadataError() const { return m_metadataError; }
    QStringList pendingFavorites() const { return m_pendingFavorites.values(); }
    Q_INVOKABLE void refreshMetadata();
    Q_INVOKABLE void setFavorite(const QString &path, bool favorite);
    QString mode() const { return m_mode; }
    bool loading() const { return m_loading; }
    int count() const { return m_items.size(); }
    int refreshToken() const { return m_refreshToken; }

    // --- QML 可调用 ---

    /// 请求加载指定模式（空字符串 = 当前模式）
    Q_INVOKABLE void load(const QString &mode = QString());

    /// 切换壁纸锁定状态
    Q_INVOKABLE void toggleLock(int row);

    /// 设为当前壁纸
    Q_INVOKABLE void setAsCurrent(int row);

    /// 获取指定行的路径
    Q_INVOKABLE QString pathAt(int row) const;

    /// 获取指定行的文件名
    Q_INVOKABLE QString filenameAt(int row) const;

    /// 获取指定行是否锁定
    Q_INVOKABLE bool lockedAt(int row) const;

    /// 获取指定行是否为当前壁纸
    Q_INVOKABLE bool isCurrentAt(int row) const;

    /// 判断文件是否为视频
    static bool isVideoFile(const QString &filename);

    /// 通过路径切换壁纸锁定状态（安全：不依赖行号）
    Q_INVOKABLE void toggleLockByPath(const QString &path);

    /// 通过路径设为当前壁纸（安全：不依赖行号）
    Q_INVOKABLE void setAsCurrentByPath(const QString &path);

    /// 更新活跃输出与壁纸路径的映射（供多屏画廊徽标展示）
    void setActiveOutputMap(const QHash<QString, QStringList> &pathToOutputs);

    /// 按路径获取详情信息（供画廊详情抽屉读取）
    Q_INVOKABLE QVariantMap itemInfoByPath(const QString &path) const;

signals:
    void metadataChanged();
    void modeChanged();
    void loadingChanged();
    void countChanged();
    void refreshTokenChanged();

    /// 操作错误
    void errorOccurred(const QString &message);

private:
    void metadataPage(int offset, quint64 generation);
    bool m_metadataUnsupported = false;
    bool m_metadataAvailable = false, m_metadataLoading = false, m_metadataAgain = false;
    quint64 m_metadataGeneration = 0, m_metadataEpoch = 0;
    qint64 m_metadataRevision = -1;
    int m_metadataRestarts = 0;
    QString m_metadataError;
    QHash<QString, QVariantMap> m_metadata, m_metadataBuffer;
    QSet<QString> m_pendingFavorites;
    DaemonClient *m_client;
    WallpaperController *m_wallpaperController;
    QString m_requestedMode;
    bool m_reloadPending = false;
    quint64 m_loadGeneration = 0;
    quint64 m_contentRevision = 0;
    void syncScheduledRows();
    int m_spaceCount = 0;
    QVector<Daemon::WallpaperPoint> m_items;
    QHash<QString, qint64> m_modifiedTimes;
    QHash<QString, QStringList> m_activeOutputsByPath;
    QString m_activePath;
    QString m_mode;
    bool m_loading = false;
    int m_refreshToken = 0;
    QSet<QString> m_pendingLockPaths;
};

// ============================================================================
// WallpaperFilterModel — 搜索 + 锁定状态过滤代理
// ============================================================================

class WallpaperFilterModel : public QSortFilterProxyModel
{
    Q_OBJECT

    /// 搜索关键词（按文件名过滤）
    Q_PROPERTY(bool favoritesOnly READ favoritesOnly WRITE setFavoritesOnly NOTIFY favoritesOnlyChanged)
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY sortKeyChanged)
    Q_PROPERTY(QString searchText READ searchText WRITE setSearchText NOTIFY searchTextChanged)

    /// 锁定状态过滤：-1=全部, 0=未锁定, 1=已锁定
    Q_PROPERTY(int lockFilter READ lockFilter WRITE setLockFilter NOTIFY lockFilterChanged)

    /// 方向过滤：""=全部, "landscape", "portrait", "square"
    Q_PROPERTY(QString orientationFilter READ orientationFilter WRITE setOrientationFilter NOTIFY orientationFilterChanged)

    /// 媒体类型过滤：""=全部, "Video", "Image"
    Q_PROPERTY(QString mediaFilter READ mediaFilter WRITE setMediaFilter NOTIFY mediaFilterChanged)

    /// 过滤后的数量
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    explicit WallpaperFilterModel(QObject *parent = nullptr);

    bool favoritesOnly() const { return m_favoritesOnly; }
    void setFavoritesOnly(bool value);
    QString sortKey() const { return m_sortKey; }
    void setSortKey(const QString &key);
    QString searchText() const { return m_searchText; }
    void setSearchText(const QString &text);

    int lockFilter() const { return m_lockFilter; }
    void setLockFilter(int filter);

    QString orientationFilter() const { return m_orientationFilter; }
    void setOrientationFilter(const QString &orientation);

    QString mediaFilter() const { return m_mediaFilter; }
    void setMediaFilter(const QString &media);

    int count() const { return rowCount(); }

    // 透传源模型的 Q_INVOKABLE 方法（将 proxy row 映射到 source row）
    Q_INVOKABLE void toggleLock(int proxyRow);
    Q_INVOKABLE void setAsCurrent(int proxyRow);
    Q_INVOKABLE QString pathAt(int proxyRow) const;
    Q_INVOKABLE QString filenameAt(int proxyRow) const;
    Q_INVOKABLE bool lockedAt(int proxyRow) const;
    Q_INVOKABLE bool isCurrentAt(int proxyRow) const;
    Q_INVOKABLE bool isVideoAt(int proxyRow) const;

    Q_INVOKABLE void toggleLockByPath(const QString &path);
    Q_INVOKABLE void setAsCurrentByPath(const QString &path);

signals:
    void favoritesOnlyChanged();
    void sortKeyChanged();
    void searchTextChanged();
    void lockFilterChanged();
    void orientationFilterChanged();
    void mediaFilterChanged();
    void countChanged();

protected:
    bool lessThan(const QModelIndex &left, const QModelIndex &right) const override;
    bool filterAcceptsRow(int sourceRow, const QModelIndex &sourceParent) const override;

private:
    bool m_favoritesOnly = false;
    QString m_sortKey = QStringLiteral("name");
    QString m_searchText;
    int m_lockFilter = -1;   // -1=全部
    QString m_orientationFilter;
    QString m_mediaFilter;
};
