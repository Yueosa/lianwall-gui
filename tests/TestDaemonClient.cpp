#include "DaemonClient.h"
#include "Constants.h"
#include "FrontendState.h"
#include "ConfigManager.h"
#include "DaemonState.h"
#include "WallpaperController.h"
#include "WallpaperListModel.h"
#include "OutputStageModel.h"

#include <QJsonDocument>
#include <QFile>
#include <QDateTime>
#include <QLocalServer>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>
#include <memory>

class TestDaemonClient : public QObject
{
    Q_OBJECT
private:
    QTemporaryDir directory;
    QLocalServer server;
    std::unique_ptr<DaemonClient> client;
    std::unique_ptr<QLocalSocket> peer;

    QJsonObject request()
    {
        QElapsedTimer wait;
        wait.start();
        while (!peer->canReadLine() && wait.elapsed() < 1000) {
            QCoreApplication::processEvents();
            peer->waitForReadyRead(5);
        }
        return QJsonDocument::fromJson(peer->readLine()).object();
    }

    void reply(quint64 id, const QString &type, const QJsonObject &payload = {})
    {
        peer->write(QJsonDocument(QJsonObject{
            {"id", static_cast<qint64>(id)}, {"type", type}, {"payload", payload},
        }).toJson(QJsonDocument::Compact) + '\n');
        peer->flush();
    }

    void event(const QString &type, const QJsonObject &data)
    {
        reply(0, "Event", {{"event", type}, {"data", data}});
    }

    static QJsonObject space(const QString &mode, const QString &path, bool locked = false)
    {
        return {{"mode", mode}, {"items", QJsonArray{QJsonObject{
            {"path", path}, {"filename", path}, {"locked", locked},
        }}}};
    }

private slots:
    void init()
    {
        QVERIFY(directory.isValid());
        const QString path = directory.path() + "/daemon.sock";
        QVERIFY(server.listen(path));
        const QString executable = directory.path() + "/fake-daemon.sh";
        QFile::remove(executable + ".called");
        QFile script(executable);
        QVERIFY(script.open(QIODevice::WriteOnly | QIODevice::Truncate));
        script.write("#!/bin/sh\nprintf called > \"$0.called\"\n");
        script.close();
        QVERIFY(script.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        client = std::make_unique<DaemonClient>(nullptr, 200, executable);
        client->setSocketPath(path);
        client->connectToDaemon();
        QTRY_VERIFY(server.hasPendingConnections());
        peer.reset(server.nextPendingConnection());
        QTRY_VERIFY(client->isConnected());
        client->setAutoReconnect(false);
    }

    void cleanup()
    {
        client.reset();
        peer.reset();
        server.close();
    }

    void logRefreshCoalescesToMostRecentFilter()
    {
        FrontendState frontend(client.get());frontend.refreshLogs("warn");auto first=request();
        frontend.refreshLogs("info");frontend.refreshLogs("error");
        reply(first["id"].toInteger(),"Logs",{{"schema_version",1},{"entries",QJsonArray{}}});
        const auto latest=request();QCOMPARE(latest["level"].toString(),QString("error"));
        reply(latest["id"].toInteger(),"Logs",{{"schema_version",1},{"entries",QJsonArray{QJsonObject{{"line","latest error"}}}}});
        QTRY_COMPARE(frontend.logs().size(),1);QTest::qWait(10);QVERIFY(!peer->canReadLine());
        QVERIFY(!frontend.pending().contains("GetLogs"));
    }

    void diagnosticsUseDraftsAndPreserveLogsAfterRefreshFailure()
    {
        FrontendState frontend(client.get());
        frontend.testVram("custom", "printf draft");frontend.testVram("custom", "duplicate");
        auto pending=request();QCOMPARE(pending["cmd"].toString(),QString("TestVram"));QCOMPARE(pending["command"].toString(),QString("printf draft"));
        QTest::qWait(10);QVERIFY(!peer->canReadLine());
        reply(pending["id"].toInteger(),"VramTest",{{"schema_version",1},{"success",true},{"used_mb",100}});
        QTRY_VERIFY(frontend.vramTest().value("success").toBool());
        frontend.refreshLogs("warn");pending=request();QCOMPARE(pending["level"].toString(),QString("warn"));
        reply(pending["id"].toInteger(),"Logs",{{"schema_version",1},{"entries",QJsonArray{QJsonObject{{"timestamp","2026-11-15T00:00:00Z"},{"line","WARN sample <text>"}}}},
              {"path","/private/daemon.jsonl"},{"active_filter","lianwall_daemon=warn"},{"environment_override",true}});
        QTRY_COMPARE(frontend.logs().size(),1);QVERIFY(frontend.logEnvironmentOverride());
        const auto exported=directory.path()+"/export.log";QVERIFY(frontend.exportLogsTo(exported));
        QFile file(exported);QVERIFY(file.open(QIODevice::ReadOnly));QCOMPARE(file.readAll(),QByteArray("2026-11-15T00:00:00Z WARN sample <text>\n"));
        QVERIFY(!file.permissions().testFlag(QFileDevice::ReadOther));
        frontend.refreshLogs("error");pending=request();reply(pending["id"].toInteger(),"Error",{{"code","internal_error"},{"message","unavailable"}});
        QTRY_COMPARE(frontend.logsError(),QString("unavailable"));QCOMPARE(frontend.logs().size(),1);
        client->disconnectFromDaemon();QTRY_VERIFY(frontend.logs().isEmpty());QVERIFY(frontend.vramTest().isEmpty());QVERIFY(frontend.logPath().isEmpty());
    }

    void allMetadataSortKeysUseTheirActualValues()
    {
        QStringList paths;
        for (int i=0;i<3;++i) {
            const QString path=directory.path()+QString("/%1.png").arg(QChar('a'+i));paths.append(path);
            QFile file(path);QVERIFY(file.open(QIODevice::WriteOnly));
            QVERIFY(file.setFileTime(QDateTime::fromSecsSinceEpoch(i==0?1000:i==1?3000:2000),QFileDevice::FileModificationTime));
        }
        WallpaperListModel model(client.get(),nullptr);model.load("Image");auto pending=request();
        QJsonArray items, metadata;
        for (int i=0;i<3;++i) {
            items.append(QJsonObject{{"path",paths[i]},{"filename",QFileInfo(paths[i]).fileName()},{"locked",i==1}});
            metadata.append(QJsonObject{{"path",paths[i]},{"favorite",i==2},{"play_count",3-i},{"display_seconds",i==0?10:i==1?30:20},{"added_at",i==0?100:i==1?300:200},{"last_used",300-i*100}});
        }
        reply(pending["id"].toInteger(),"Space",{{"mode","Image"},{"items",items}});QTRY_COMPARE(model.count(),3);
        model.refreshMetadata();pending=request();reply(pending["id"].toInteger(),"Library",{{"schema_version",1},{"revision",1},{"entries",metadata},{"next_offset",QJsonValue::Null}});QTRY_VERIFY(model.metadataAvailable());
        WallpaperFilterModel filtered;filtered.setSourceModel(&model);
        const QList<QPair<QString,int>> cases{{"name",0},{"modified",1},{"added",1},{"recent",0},{"count",0},{"duration",1}};
        for (const auto &test:cases) {filtered.setSortKey(test.first);QCOMPARE(filtered.sortKey(),test.first);QCOMPARE(filtered.pathAt(0),paths[test.second]);}
        filtered.setSortKey("unknown");QCOMPARE(filtered.sortKey(),QString("duration"));
        filtered.setFavoritesOnly(true);QCOMPARE(filtered.count(),1);QCOMPARE(filtered.pathAt(0),paths[2]);
        filtered.setSearchText("no-such-name");QCOMPARE(filtered.count(),0);
        filtered.setSearchText("");QCOMPARE(filtered.count(),1);
        filtered.setFavoritesOnly(false);filtered.setLockFilter(1);QCOMPARE(filtered.count(),1);QCOMPARE(filtered.pathAt(0),paths[1]);
        filtered.setLockFilter(-1);QCOMPARE(filtered.count(),3);
    }

    void metadataTransportFailureIsNotAnUnsupportedService()
    {
        WallpaperListModel model(client.get(), nullptr);
        model.refreshMetadata();auto pending=request();
        reply(pending["id"].toInteger(),"Error",{{"code","connection_lost"},{"message","Disconnected"}});
        QTRY_VERIFY(!model.metadataError().isEmpty());QVERIFY(!model.metadataUnsupported());
        model.refreshMetadata();pending=request();
        reply(pending["id"].toInteger(),"Error",{{"code","invalid_request"},{"message","Unknown GetLibrary"}});
        QTRY_VERIFY(model.metadataUnsupported());
        model.refreshMetadata();pending=request();
        reply(pending["id"].toInteger(),"Library",{{"schema_version",1},{"revision",1},{"entries",QJsonArray{}},{"next_offset",QJsonValue::Null}});
        QTRY_VERIFY(model.metadataAvailable());QVERIFY(!model.metadataUnsupported());
    }

    void metadataPagingRejectsMixedRevisions()
    {
        WallpaperListModel model(client.get(), nullptr);
        model.refreshMetadata();
        auto pending = request();
        QCOMPARE(pending["cmd"].toString(), QString("GetLibrary"));
        reply(pending["id"].toInteger(), "Library", {{"schema_version",1}, {"revision",1}, {"next_offset",1},
            {"entries", QJsonArray{QJsonObject{{"path","/old.jpg"}, {"favorite",true}}}}});
        pending = request(); QCOMPARE(pending["offset"].toInt(), 1);
        reply(pending["id"].toInteger(), "Library", {{"schema_version",1}, {"revision",2}, {"next_offset",QJsonValue::Null}, {"entries",QJsonArray{}}});
        pending = request(); QCOMPARE(pending["offset"].toInt(), 0);
        QVERIFY(!model.metadataAvailable());
        reply(pending["id"].toInteger(), "Library", {{"schema_version",1}, {"revision",2}, {"next_offset",QJsonValue::Null},
            {"entries", QJsonArray{QJsonObject{{"path","/new.jpg"}, {"favorite",true}}}}});
        QTRY_VERIFY(model.metadataAvailable());
        model.setFavorite("/old.jpg", false);
        QTest::qWait(10); QVERIFY(!peer->canReadLine());
        model.setFavorite("/new.jpg", false);
        pending = request(); QCOMPARE(pending["path"].toString(), QString("/new.jpg"));
        reply(pending["id"].toInteger(), "Error", {{"code","internal_error"},{"message","disk full"}});
        QTRY_VERIFY(model.pendingFavorites().isEmpty());
    }

    void favoriteUsesAcknowledgementAndCoalescesDuplicateClicks()
    {
        WallpaperListModel model(client.get(), nullptr);
        model.load("Image");
        auto pending = request(); reply(pending["id"].toInteger(), "Space", space("Image", "/wall.jpg"));
        QTRY_COMPARE(model.count(), 1);
        model.refreshMetadata(); pending = request();
        reply(pending["id"].toInteger(), "Library", {{"schema_version",1}, {"revision",1}, {"next_offset",QJsonValue::Null},
            {"entries",QJsonArray{QJsonObject{{"path","/wall.jpg"},{"favorite",false},{"play_count",4},{"display_seconds",120}}}}});
        QTRY_VERIFY(model.metadataAvailable());
        model.setFavorite("/wall.jpg",true); model.setFavorite("/wall.jpg",true);
        pending = request(); QCOMPARE(pending["cmd"].toString(), QString("SetFavorite"));
        QVERIFY(!model.index(0).data(WallpaperListModel::FavoriteRole).toBool());
        QTest::qWait(10); QVERIFY(!peer->canReadLine());
        reply(pending["id"].toInteger(),"Ok"); pending = request();
        reply(pending["id"].toInteger(), "Library", {{"schema_version",1}, {"revision",2}, {"next_offset",QJsonValue::Null},
            {"entries",QJsonArray{QJsonObject{{"path","/wall.jpg"},{"favorite",true},{"play_count",4},{"display_seconds",120}}}}});
        QTRY_VERIFY(model.index(0).data(WallpaperListModel::FavoriteRole).toBool());
        WallpaperFilterModel filtered; filtered.setSourceModel(&model); filtered.setFavoritesOnly(true);
        QCOMPARE(filtered.count(),1);
        QSignalSpy errors(&model, &WallpaperListModel::errorOccurred);
        model.setFavorite("/wall.jpg",false);pending=request();reply(pending["id"].toInteger(),"Error",{{"code","internal_error"},{"message","disk full"}});
        QTRY_COMPARE(errors.count(),1);
        QVERIFY(model.index(0).data(WallpaperListModel::FavoriteRole).toBool());
        QCOMPARE(filtered.count(),1);
    }

    void unsolicitedEngineSnapshotDoesNotConsumeTaggedQuery()
    {
        QSignalSpy snapshot(client.get(), &DaemonClient::initialEngineInfoReceived);
        int callbacks = 0;
        client->query("GetEngineInfo", {}, [&](const Daemon::Response &response) {
            ++callbacks;
            QCOMPARE(response.payload.value("schema_version").toInt(), 1);
        });
        const auto pending = request();
        reply(0, "EngineInfo", {{"schema_version", 1}});
        QTRY_COMPARE(snapshot.count(), 1);
        QCOMPARE(callbacks, 0);
        reply(pending["id"].toInteger(), "EngineInfo", {{"schema_version", 1}});
        QTRY_COMPARE(callbacks, 1);
    }

    void hookArrayPayloadIsPreserved()
    {
        bool received = false;
        client->query("ListHooks", {}, [&](const Daemon::Response &response) {
            received = true;
            QVERIFY(response.rawPayload.isArray());
            QCOMPARE(response.rawPayload.toArray().size(), 1);
        });
        const auto pending = request();
        peer->write(QJsonDocument(QJsonObject{
            {"id", pending["id"]}, {"type", "HookList"},
            {"payload", QJsonArray{QJsonObject{{"name", "test-hook"}}}},
        }).toJson(QJsonDocument::Compact) + '\n');
        peer->flush();
        QTRY_VERIFY(received);
    }

    void imageArgumentsUseNewKeyForSnapshotEventAndMutation()
    {
        ConfigManager config(client.get());
        config.reload();
        const auto query = request();
        reply(query["id"].toInteger(), "Config", {{"key", QJsonValue::Null},
              {"value", QJsonObject{{"image_engine", QJsonObject{{"awww_args", QJsonArray{"--transition-type", "fade"}}}}}}});
        QTRY_COMPARE(config.awwwArgs(), (QStringList{"--transition-type", "fade"}));
        event("ConfigChanged", {{"key", "image_engine.awww_args"}, {"new_value", QJsonArray{"--transition-type", "outer"}}});
        QTRY_COMPARE(config.awwwArgs(), (QStringList{"--transition-type", "outer"}));
        config.setAwwwArgs({"--transition-type", "wipe"});
        const auto mutation = request();
        QCOMPARE(mutation["key"].toString(), QString("image_engine.awww_args"));
        QCOMPARE(mutation["value"].toArray(), (QJsonArray{"--transition-type", "wipe"}));
        reply(mutation["id"].toInteger(), "Ok");
    }

    void configDropsSnapshotInvalidatedByEventAndCoalescesReloads()
    {
        ConfigManager config(client.get());
        config.reload();
        const auto first = request();
        config.reload();
        config.reload();
        event("ConfigChanged", {{"key", "image_engine.awww_args"}, {"new_value", QJsonArray{"fresh"}}});
        QTRY_COMPARE(config.awwwArgs(), (QStringList{"fresh"}));
        reply(first["id"].toInteger(), "Config", {{"value", QJsonObject{{"image_engine", QJsonObject{{"awww_args", QJsonArray{"old"}}}}}}});
        const auto second = request();
        QVERIFY(!second.isEmpty());
        QCOMPARE(config.awwwArgs(), (QStringList{"fresh"}));
        reply(second["id"].toInteger(), "Config", {{"value", QJsonObject{{"image_engine", QJsonObject{{"awww_args", QJsonArray{"current"}}}}}}});
        QTRY_COMPARE(config.awwwArgs(), (QStringList{"current"}));
        QTest::qWait(20);
        QVERIFY(!peer->canReadLine());
        QVERIFY(config.configLoaded());
        client->disconnectFromDaemon();
        QVERIFY(!config.configLoaded());
    }

    void destroyedConfigManagerDoesNotReceivePendingCallbacks()
    {
        auto config = std::make_unique<ConfigManager>(client.get());
        config->reload();
        const auto query = request();
        config->setAwwwArgs({"test"});
        const auto mutation = request();
        config.reset();
        reply(query["id"].toInteger(), "Config", {{"value", QJsonObject{}}});
        reply(mutation["id"].toInteger(), "Error", {{"code", "InvalidRequest"}, {"message", "rejected"}});
        QTest::qWait(20);
        QVERIFY(client->isConnected());
    }

    void explicitDaemonPathNeverFallsBackToSystemInstall()
    {
        const auto previous = qgetenv("LIANWALL_DAEMON_EXECUTABLE");
        const auto path = directory.path() + "/unavailable-dev-daemon";
        qputenv("LIANWALL_DAEMON_EXECUTABLE", path.toUtf8());
        const auto resolved = LianwallGui::Paths::findLianwalld();
        if (previous.isNull()) qunsetenv("LIANWALL_DAEMON_EXECUTABLE");
        else qputenv("LIANWALL_DAEMON_EXECUTABLE", previous);
        QCOMPARE(resolved, path);
    }

    void restartWaitsForOldSocketRemovalBeforeLaunching()
    {
        int callbacks = 0;
        client->restartDaemon([&](const Daemon::Response &response) {
            ++callbacks;
            QCOMPARE(response.type, Daemon::ResponseType::Ok);
        });
        const auto shutdown = request();
        QCOMPARE(shutdown["cmd"].toString(), QString("Shutdown"));
        reply(shutdown["id"].toInteger(), "Ok");
        QTRY_VERIFY(!client->isConnected());
        const QString marker = directory.path() + "/fake-daemon.sh.called";
        QTest::qWait(350);
        QVERIFY(!QFile::exists(marker));
        QCOMPARE(callbacks, 0);
        server.close();
        QLocalServer::removeServer(directory.path() + "/daemon.sock");
        QTRY_COMPARE(callbacks, 1);
        QTRY_VERIFY(QFile::exists(marker));
        client->setAutoReconnect(false);
    }

    void oversizedRequestIsRejectedWithoutDisconnectingOrSending()
    {
        int callbacks = 0;
        client->setConfig("video_engine.mpv_args", QJsonArray{QString(1024 * 1024, 'x')}, [&](const Daemon::Response &response) {
            ++callbacks;
            QCOMPARE(response.payload["code"].toString(), QString("request_too_large"));
        });
        QCOMPARE(callbacks, 1);
        QVERIFY(client->isConnected());
        QTest::qWait(20);
        QVERIFY(!peer->canReadLine());
    }

    void oversizedUnterminatedResponseResetsConnection()
    {
        QSignalSpy errors(client.get(), &DaemonClient::errorOccurred);
        const QByteArray oversized(64 * 1024 * 1024 + 1, ' ');
        QCOMPARE(peer->write(oversized), qint64(oversized.size()));
        peer->flush();
        QTRY_VERIFY_WITH_TIMEOUT(!client->isConnected(), 5000);
        QVERIFY(!errors.isEmpty());
        QVERIFY(errors.first().first().toString().contains("frame limit"));
    }

    void manualDisconnectNotifiesPending()
    {
        int completed = 0;
        client->ping([&](const Daemon::Response &response) {
            ++completed;
            QCOMPARE(response.type, Daemon::ResponseType::Error);
        });
        QVERIFY(request().contains("id"));
        client->disconnectFromDaemon();
        QTRY_COMPARE_WITH_TIMEOUT(completed, 1, 1000);
        QVERIFY(!client->isConnected());
    }

    void taggedStatusDoesNotConsumeInitialSync()
    {
        QSignalSpy initial(client.get(), &DaemonClient::initialStatusReceived);
        client->subscribe({Daemon::EventType::All}, true);
        const auto subscription = request();
        reply(subscription["id"].toInteger(), "Subscribed");
        QTest::qWait(10);
        int completed = 0;
        client->getStatus([&](const Daemon::Response &) { ++completed; });
        const auto status = request();
        reply(status["id"].toInteger(), "Status", {{"mode", "Image"}});
        reply(0, "Status", {{"mode", "Video"}});
        QTRY_COMPARE_WITH_TIMEOUT(completed, 1, 1000);
        QCOMPARE(initial.count(), 1);
    }

    void subscriptionWithoutSyncDoesNotStealStatus()
    {
        client->subscribe({Daemon::EventType::All}, false);
        const auto subscription = request();
        reply(subscription["id"].toInteger(), "Subscribed");
        QTest::qWait(10);
        int completed = 0;
        client->getStatus([&](const Daemon::Response &) { ++completed; });
        const auto status = request();
        reply(status["id"].toInteger(), "Status");
        QTRY_COMPARE_WITH_TIMEOUT(completed, 1, 1000);
    }
    void timeoutFailsPendingOnceAndAllowsReentrantFailure()
    {
        int completed = 0;
        int nested = 0;
        client->ping([&](const Daemon::Response &response) {
            ++completed;
            QCOMPARE(response.payload["code"].toString(), QString("timeout"));
            QVERIFY(!client->isConnected());
            client->ping([&](const Daemon::Response &) { ++nested; });
        });
        QVERIFY(request().contains("id"));
        QTRY_COMPARE_WITH_TIMEOUT(completed, 1, 1000);
        QCOMPARE(nested, 1);
        client->disconnectFromDaemon();
        QCOMPARE(completed, 1);
    }

    void malformedResponseFailsPending()
    {
        int completed = 0;
        client->ping([&](const Daemon::Response &response) {
            ++completed;
            QCOMPARE(response.payload["code"].toString(), QString("protocol_error"));
        });
        QVERIFY(request().contains("id"));
        peer->write("not json\n");
        peer->flush();
        QTRY_COMPARE_WITH_TIMEOUT(completed, 1, 1000);
        QVERIFY(!client->isConnected());
    }

    void outOfOrderRepliesMatchIds()
    {
        QStringList order;
        client->ping([&](const Daemon::Response &) { order.append("first"); });
        const auto first = request();
        client->getStatus([&](const Daemon::Response &) { order.append("second"); });
        const auto second = request();
        reply(second["id"].toInteger(), "Status");
        reply(first["id"].toInteger(), "Pong");
        QTRY_COMPARE(order.size(), 2);
        QCOMPARE(order, QStringList({"second", "first"}));
    }

    void missingInitialSnapshotTimesOut()
    {
        client->subscribe({Daemon::EventType::All}, true);
        const auto subscription = request();
        reply(subscription["id"].toInteger(), "Subscribed");
        QTRY_VERIFY_WITH_TIMEOUT(!client->isConnected(), 1000);
    }

    void operationWaitsForItsOwnReply()
    {
        WallpaperController controller(client.get());
        QSignalSpy refreshed(&controller, &WallpaperController::refreshRequested);
        QVERIFY(controller.next());
        const auto command = request();
        QVERIFY(controller.busy());
        QVERIFY(!controller.setWallpaper("/another.jpg"));
        event("WallpaperChanged", {{"path", "/external.jpg"}, {"mode", "Image"}});
        QTest::qWait(10);
        QVERIFY(controller.busy());
        reply(command["id"].toInteger(), "Ok");
        QTRY_VERIFY(!controller.busy());
        QCOMPARE(refreshed.count(), 1);
        QVERIFY(controller.prev());
        QVERIFY(controller.busy());
        // A late reply for the previous command cannot complete this command.
        reply(command["id"].toInteger(), "Ok");
        QTest::qWait(10);
        QVERIFY(controller.busy());
        const auto nextCommand = request();
        reply(nextCommand["id"].toInteger(), "Ok");
        QTRY_VERIFY(!controller.busy());
    }

    void disconnectedOperationHasUnknownResult()
    {
        WallpaperController controller(client.get());
        QSignalSpy errors(&controller, &WallpaperController::errorOccurred);
        QVERIFY(controller.setWallpaper("/sample.jpg"));
        QVERIFY(request().contains("id"));
        client->disconnectFromDaemon();
        QVERIFY(!controller.busy());
        QCOMPARE(errors.count(), 1);
        QCOMPARE(errors.at(0).at(0).toString(), QString("result_unknown"));
        QVERIFY(!controller.next());
    }

    void modelKeepsLatestLoadIntent()
    {
        WallpaperController controller(client.get());
        WallpaperListModel model(client.get(), &controller);
        model.load("Video");
        const auto old = request();
        model.load("Video");
        model.load("Image");
        reply(old["id"].toInteger(), "Space", space("Video", "/old.mp4"));
        const auto latest = request();
        QCOMPARE(latest["mode"].toString(), QString("Image"));
        QCOMPARE(model.count(), 0);
        reply(latest["id"].toInteger(), "Space", space("Image", "/new.jpg"));
        QTRY_VERIFY(!model.loading());
        QCOMPARE(model.pathAt(0), QString("/new.jpg"));
    }

    void modelDropsSnapshotInvalidatedByEvent()
    {
        WallpaperController controller(client.get());
        WallpaperListModel model(client.get(), &controller);
        model.load();
        const auto old = request();
        event("SpaceUpdated", {{"mode", "Video"}});
        reply(old["id"].toInteger(), "Space", space("Video", "/old.mp4"));
        const auto latest = request();
        QCOMPARE(model.count(), 0);
        reply(latest["id"].toInteger(), "Space", space("Video", "/new.mp4"));
        QTRY_VERIFY(!model.loading());
        QCOMPARE(model.pathAt(0), QString("/new.mp4"));
    }

    void lockReplyDoesNotInvertRefreshedState()
    {
        WallpaperController controller(client.get());
        WallpaperListModel model(client.get(), &controller);
        model.load();
        auto load = request();
        reply(load["id"].toInteger(), "Space", space("Image", "/image.jpg"));
        QTRY_VERIFY(!model.loading());
        model.toggleLock(0);
        const auto lock = request();
        model.load();
        load = request();
        reply(load["id"].toInteger(), "Space", space("Image", "/image.jpg", true));
        QTRY_VERIFY(!model.loading());
        reply(lock["id"].toInteger(), "Ok");
        QTest::qWait(10);
        QVERIFY(model.lockedAt(0));
    }

    void disconnectReleasesModelLoading()
    {
        WallpaperController controller(client.get());
        WallpaperListModel model(client.get(), &controller);
        model.load();
        QVERIFY(request().contains("id"));
        QVERIFY(model.loading());
        client->disconnectFromDaemon();
        QVERIFY(!model.loading());
    }

    void stateDoesNotOverwriteNewEventWithOldSnapshot()
    {
        DaemonState state(client.get());
        state.refresh();
        const auto old = request();
        event("WallpaperChanged", {{"path", "/new.jpg"}, {"filename", "new.jpg"}, {"mode", "Image"}, {"trigger", "manual_set"}});
        reply(old["id"].toInteger(), "Status", {{"mode", "Video"}, {"current", "/old.mp4"}});
        const auto latest = request();
        QCOMPARE(state.currentPath(), QString("/new.jpg"));
        reply(latest["id"].toInteger(), "Status", {{"mode", "Image"}, {"current", "/new.jpg"}, {"next_switch_secs", 100}});
        QTRY_COMPARE(state.nextSwitchSecs(), 100);
        QCOMPARE(state.mode(), QString("Image"));
    }

    void unsolicitedScheduleSnapshotRefreshesCountdown()
    {
        DaemonState state(client.get());
        reply(0, "Status", {{"mode", "Video"}, {"next_switch_secs", 80}});
        QTRY_COMPARE(state.nextSwitchSecs(), 80);
        reply(0, "Status", {{"mode", "Video"}, {"next_switch_secs", QJsonValue::Null}});
        QTRY_COMPARE(state.nextSwitchSecs(), -1);
    }

    void reconnectResubscribesWithoutReplayingMutation()
    {
        DaemonState state(client.get());
        WallpaperController controller(client.get());
        QSignalSpy errors(&controller, &WallpaperController::errorOccurred);
        QVERIFY(controller.next());
        const auto oldCommand = request();
        peer->abort();
        QTRY_VERIFY(!client->isConnected());
        QTRY_VERIFY(!controller.busy());
        QCOMPARE(errors.count(), 1);
        client->connectToDaemon();
        QTRY_VERIFY(server.hasPendingConnections());
        peer.reset(server.nextPendingConnection());
        QTRY_VERIFY(client->isConnected());
        client->setAutoReconnect(false);
        const auto subscription = request();
        QCOMPARE(subscription["cmd"].toString(), QString("Subscribe"));
        reply(subscription["id"].toInteger(), "Subscribed");
        reply(0, "Status", {{"mode", "Image"}, {"current", "/actual.jpg"}});
        QTRY_COMPARE(state.currentPath(), QString("/actual.jpg"));
        QVERIFY(controller.next());
        const auto newCommand = request();
        reply(oldCommand["id"].toInteger(), "Ok");
        QTest::qWait(10);
        QVERIFY(controller.busy());
        reply(newCommand["id"].toInteger(), "Ok");
        QTRY_VERIFY(!controller.busy());
        QCOMPARE(errors.count(), 1);
    }

    void operationTimeoutReleasesBusy()
    {
        WallpaperController controller(client.get());
        QSignalSpy errors(&controller, &WallpaperController::errorOccurred);
        QVERIFY(controller.next());
        QVERIFY(request().contains("id"));
        QTRY_VERIFY_WITH_TIMEOUT(!controller.busy(), 2500);
        QCOMPARE(errors.count(), 1);
        QCOMPARE(errors.at(0).at(0).toString(), QString("result_unknown"));
        QVERIFY(!client->isConnected());
    }

    void mismatchedResponseTypeFailsPending()
    {
        int completed = 0;
        client->ping([&](const Daemon::Response &response) {
            ++completed;
            QCOMPARE(response.payload["code"].toString(), QString("protocol_error"));
        });
        const auto ping = request();
        reply(ping["id"].toInteger(), "Status");
        QTRY_COMPARE_WITH_TIMEOUT(completed, 1, 1000);
        QVERIFY(!client->isConnected());
    }

    void daemonTimeoutAlsoResetsSession()
    {
        WallpaperController controller(client.get());
        QSignalSpy errors(&controller, &WallpaperController::errorOccurred);
        QVERIFY(controller.next());
        const auto command = request();
        reply(command["id"].toInteger(), "Error", {{"code", "timeout"}, {"message", "Command timeout"}});
        QTRY_VERIFY(!controller.busy());
        QVERIFY(!client->isConnected());
        QCOMPARE(errors.count(), 1);
        QCOMPARE(errors.at(0).at(0).toString(), QString("result_unknown"));
    }

    void peerShutdownDoesNotAutoStartDaemonAgain()
    {
        client->setAutoReconnect(true);
        server.close();
        peer->abort();
        QTRY_VERIFY(!client->isConnected());
        // Also cover the subsequent reconnect failure, not just PeerClosedError.
        QTest::qWait(1200);
        QVERIFY(!QFile::exists(directory.path() + "/fake-daemon.sh.called"));
        client->setAutoReconnect(false);
    }

    void outputStagePopulatesGeometryPlaybackAndCoalescesEvents()
    {
        DaemonState state(client.get());
        FrontendState frontend(client.get());
        ConfigManager config(client.get());
        WallpaperListModel wallpapers(client.get(), nullptr);
        OutputStageModel stage(client.get(), &state, &frontend, &config, &wallpapers);

        // 先加载壁纸空间以验证 ActiveOutputsRole 反向同步
        wallpapers.load("Video");
        auto pending = request();
        QCOMPARE(pending["cmd"].toString(), QString("GetSpace"));
        reply(pending["id"].toInteger(), "Space", {{"mode", "Video"}, {"items", QJsonArray{
            QJsonObject{{"path", "/walls/land.mp4"}, {"filename", "land.mp4"}, {"locked", false}},
            QJsonObject{{"path", "/walls/port.jpg"}, {"filename", "port.jpg"}, {"locked", false}},
        }}});
        QTRY_COMPARE(wallpapers.count(), 2);

        // 触发 GetOutputs 并返回带逻辑几何的双屏（横屏 + 竖屏）
        frontend.refreshOutputs();
        pending = request();
        QCOMPARE(pending["cmd"].toString(), QString("GetOutputs"));
        reply(pending["id"].toInteger(), "Outputs", {
            {"schema_version", 1},
            {"available", true},
            {"truncated", false},
            {"protocols", QJsonObject{{"compositor", true}, {"layer_shell", true}, {"viewporter", true}}},
            {"outputs", QJsonArray{
                QJsonObject{{"registry_id", 1}, {"name", "DP-1"}, {"width", 2560}, {"height", 1440},
                            {"refresh_millihz", 144000}, {"integer_scale", 1}, {"transform", 0},
                            {"native_selectable", true}, {"x", 1080}, {"y", 240},
                            {"logical_width", 2560}, {"logical_height", 1440}},
                QJsonObject{{"registry_id", 2}, {"name", "HDMI-A-1"}, {"width", 1920}, {"height", 1080},
                            {"refresh_millihz", 60000}, {"integer_scale", 1}, {"transform", 3},
                            {"native_selectable", true}, {"x", 0}, {"y", 0},
                            {"logical_width", 1080}, {"logical_height", 1920}},
            }},
        });
        QTRY_COMPARE(stage.count(), 2);
        QCOMPARE(stage.detectedMonitorCount(), 2);
        QVERIFY(stage.multiOutputCapable());
        QCOMPARE(stage.index(0).data(OutputStageModel::OrientationRole).toString(), QString("landscape"));
        QCOMPARE(stage.index(1).data(OutputStageModel::OrientationRole).toString(), QString("portrait"));
        QCOMPARE(stage.index(0).data(OutputStageModel::LogicalXRole).toInt(), 1080);
        QCOMPARE(stage.index(1).data(OutputStageModel::LogicalHeightRole).toInt(), 1920);

        // 应答两路 GetOutputPlayback
        for (int i = 0; i < 2; ++i) {
            auto q = request();
            QCOMPARE(q["cmd"].toString(), QString("GetOutputPlayback"));
            const QString out = q["output"].toString();
            if (out == "DP-1") {
                reply(q["id"].toInteger(), "OutputPlayback", {
                    {"revision", 1}, {"phase", "running"}, {"current", "/walls/land.mp4"},
                    {"media", "Video"}, {"output", "DP-1"}, {"decoder", "vulkan"},
                    {"rotation_interval_secs", 600}, {"paused", false}, {"next_switch_secs", 420},
                    {"can_go_back", true}, {"can_go_forward", true}, {"vram_degraded", false},
                });
            } else {
                reply(q["id"].toInteger(), "OutputPlayback", {
                    {"revision", 1}, {"phase", "running"}, {"current", "/walls/port.jpg"},
                    {"media", "Image"}, {"output", "HDMI-A-1"},
                    {"rotation_interval_secs", 300}, {"paused", true}, {"next_switch_secs", QJsonValue::Null},
                    {"can_go_back", false}, {"can_go_forward", true}, {"vram_degraded", true},
                });
            }
        }
        QTRY_COMPARE(stage.index(0).data(OutputStageModel::CurrentPathRole).toString(), QString("/walls/land.mp4"));
        QTRY_COMPARE(stage.index(1).data(OutputStageModel::CurrentPathRole).toString(), QString("/walls/port.jpg"));
        QVERIFY(stage.hasAnyVramDegraded());
        QCOMPARE(wallpapers.index(0).data(WallpaperListModel::ActiveOutputsRole).toStringList(), QStringList{"DP-1"});
        QCOMPARE(wallpapers.index(1).data(WallpaperListModel::ActiveOutputsRole).toStringList(), QStringList{"HDMI-A-1"});

        // 连续 OutputChanged 事件应合并为单次 GetOutputPlayback 刷新
        event("OutputChanged", {{"output", "HDMI-A-1"}, {"reason", "presented"}});
        event("OutputChanged", {{"output", "HDMI-A-1"}, {"reason", "rotation_changed"}});
        auto coalesced = request();
        QCOMPARE(coalesced["cmd"].toString(), QString("GetOutputPlayback"));
        QCOMPARE(coalesced["output"].toString(), QString("HDMI-A-1"));
        reply(coalesced["id"].toInteger(), "OutputPlayback", {
            {"revision", 2}, {"phase", "running"}, {"current", "/walls/port.jpg"},
            {"media", "Image"}, {"output", "HDMI-A-1"}, {"rotation_interval_secs", 0}, {"paused", true},
        });
        QTest::qWait(180);
        QVERIFY(!peer->canReadLine());
    }

    void outputStageMutationsStepAllAndConfigOverrides()
    {
        DaemonState state(client.get());
        FrontendState frontend(client.get());
        ConfigManager config(client.get());
        OutputStageModel stage(client.get(), &state, &frontend, &config);

        frontend.refreshOutputs();
        auto q = request();
        reply(q["id"].toInteger(), "Outputs", {
            {"schema_version", 1}, {"available", true}, {"truncated", false},
            {"protocols", QJsonObject{{"compositor", true}}},
            {"outputs", QJsonArray{
                QJsonObject{{"registry_id", 1}, {"name", "DP-1"}, {"width", 2560}, {"height", 1440}, {"native_selectable", true}},
                QJsonObject{{"registry_id", 2}, {"name", "HDMI-A-1"}, {"width", 1080}, {"height", 1920}, {"native_selectable", true}},
            }},
        });
        QTRY_COMPARE(stage.count(), 2);
        for (int i = 0; i < 2; ++i) {
            auto pb = request();
            reply(pb["id"].toInteger(), "OutputPlayback", {{"revision", 1}, {"phase", "idle"}, {"output", pb["output"].toString()}});
        }

        // 单屏投送壁纸
        stage.setOutputWallpaper("HDMI-A-1", "/walls/p1.jpg");
        QVERIFY(stage.index(1).data(OutputStageModel::BusyRole).toBool());
        auto setReq = request();
        QCOMPARE(setReq["cmd"].toString(), QString("SetOutputWallpaper"));
        QCOMPARE(setReq["output"].toString(), QString("HDMI-A-1"));
        QCOMPARE(setReq["path"].toString(), QString("/walls/p1.jpg"));
        reply(setReq["id"].toInteger(), "Ok");
        QTRY_VERIFY(!stage.index(1).data(OutputStageModel::BusyRole).toBool());
        // Drain follow-up GetOutputPlayback + GetStatus
        for (int i = 0; i < 2; ++i) {
            auto follow = request();
            if (follow["cmd"].toString() == "GetOutputPlayback")
                reply(follow["id"].toInteger(), "OutputPlayback", {{"revision", 2}, {"phase", "running"}, {"current", "/walls/p1.jpg"}});
            else if (follow["cmd"].toString() == "GetStatus")
                reply(follow["id"].toInteger(), "Status", {{"mode", "Video"}, {"engine", "native"}});
        }

        // 批量步进全部屏幕 + 部分失败上报
        QSignalSpy errors(&stage, &OutputStageModel::operationError);
        stage.stepAllOutputs(false);
        QVERIFY(stage.batchBusy());
        auto batchReq = request();
        QCOMPARE(batchReq["cmd"].toString(), QString("StepAllOutputs"));
        QCOMPARE(batchReq["backwards"].toBool(), false);
        peer->write(QJsonDocument(QJsonObject{
            {"id", batchReq["id"]}, {"type", "OutputBatch"},
            {"payload", QJsonArray{
                QJsonObject{{"output", "DP-1"}, {"success", true}, {"error", QJsonValue::Null}},
                QJsonObject{{"output", "HDMI-A-1"}, {"success", false}, {"error", "empty space"}},
            }},
        }).toJson(QJsonDocument::Compact) + '\n');
        peer->flush();
        QTRY_VERIFY(!stage.batchBusy());
        QCOMPARE(errors.count(), 1);
        QVERIFY(errors.first().first().toString().contains("HDMI-A-1"));
        // Drain follow-up queries
        for (int i = 0; i < 3; ++i) {
            auto follow = request();
            if (follow["cmd"].toString() == "GetOutputPlayback")
                reply(follow["id"].toInteger(), "OutputPlayback", {{"revision", 3}, {"phase", "running"}});
            else if (follow["cmd"].toString() == "GetStatus")
                reply(follow["id"].toInteger(), "Status", {{"mode", "Video"}, {"engine", "native"}});
        }

        // ConfigManager per-output override atomic merge & clear
        config.setOutputOverride("HDMI-A-1", {{"fit", "fit"}, {"decode", "software"}});
        auto cfgReq = request();
        QCOMPARE(cfgReq["cmd"].toString(), QString("SetConfig"));
        QCOMPARE(cfgReq["key"].toString(), QString("multi_output.outputs"));
        const auto hdmiObj = cfgReq["value"].toObject().value("HDMI-A-1").toObject();
        QCOMPARE(hdmiObj.value("fit").toString(), QString("fit"));
        QCOMPARE(hdmiObj.value("decode").toString(), QString("software"));
        reply(cfgReq["id"].toInteger(), "Ok");
    }

    void externalBackendFallsBackToUnifiedSingleStage()
    {
        DaemonState state(client.get());
        FrontendState frontend(client.get());
        ConfigManager config(client.get());
        OutputStageModel stage(client.get(), &state, &frontend, &config);

        frontend.refreshEngine();
        auto engReq = request();
        QCOMPARE(engReq["cmd"].toString(), QString("GetEngineInfo"));
        reply(engReq["id"].toInteger(), "EngineInfo", {
            {"schema_version", 1},
            {"configured_image", "awww"},
            {"configured_video", "mpvpaper"},
            {"configured_decode", "software"},
            {"active_backend", "mpvpaper"},
            {"backends", QJsonArray{}},
            {"native", QJsonValue::Null},
        });
        // Drain auto Subscribe from refreshEngine
        auto subReq = request();
        QCOMPARE(subReq["cmd"].toString(), QString("Subscribe"));
        reply(subReq["id"].toInteger(), "Subscribed", {{"session_id", "s1"}, {"subscribed_events", QJsonArray{"all"}}});
        reply(0, "Status", {{"mode", "Video"}, {"engine", "mpvpaper"}, {"current", "/walls/legacy.mp4"}});
        reply(0, "EngineInfo", {{"schema_version", 1}, {"configured_image", "awww"}, {"configured_video", "mpvpaper"}, {"active_backend", "mpvpaper"}, {"backends", QJsonArray{}}, {"native", QJsonValue::Null}});

        frontend.refreshOutputs();
        auto outReq = request();
        reply(outReq["id"].toInteger(), "Outputs", {
            {"schema_version", 1}, {"available", true}, {"truncated", false},
            {"protocols", QJsonObject{}},
            {"outputs", QJsonArray{
                QJsonObject{{"registry_id", 1}, {"name", "DP-1"}, {"width", 2560}, {"height", 1440}, {"native_selectable", true}},
                QJsonObject{{"registry_id", 2}, {"name", "HDMI-A-1"}, {"width", 1080}, {"height", 1920}, {"native_selectable", true}},
            }},
        });
        QTRY_COMPARE(stage.detectedMonitorCount(), 2);
        QVERIFY(stage.externalBackendActive());
        QVERIFY(!stage.multiOutputCapable());
        QCOMPARE(stage.count(), 1);

        // 外部后端下 nextOutput 应回退至传统 Next 指令
        stage.nextOutput("DP-1");
        auto nextReq = request();
        QCOMPARE(nextReq["cmd"].toString(), QString("Next"));
        reply(nextReq["id"].toInteger(), "Ok");
    }

};

QTEST_GUILESS_MAIN(TestDaemonClient)
#include "TestDaemonClient.moc"
