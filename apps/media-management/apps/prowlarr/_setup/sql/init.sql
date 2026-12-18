-- TODO : Table Config check pass

-- AppSyncProfiles
DELETE FROM AppSyncProfiles;
INSERT INTO AppSyncProfiles (Id, Name, EnableRss, EnableInteractiveSearch, EnableAutomaticSearch, MinimumSeeders)
VALUES
(1, 'Standard', 1, 1, 1, 1);

-- ApplicationIndexerMapping
DELETE FROM ApplicationIndexerMapping;
INSERT INTO ApplicationIndexerMapping (Id, IndexerId, AppId, RemoteIndexerId, RemoteIndexerName)
VALUES
(1, 1, 1, 1, NULL),
(2, 1, 2, 1, NULL),
(3, 2, 1, 2, NULL),
(4, 2, 2, 2, NULL),
(5, 3, 1, 3, NULL),
(6, 3, 2, 3, NULL),
(7, 4, 1, 4, NULL),
(8, 5, 1, 5, NULL),
(9, 5, 2, 4, NULL),
(10, 7, 1, 6, NULL),
(11, 7, 2, 5, NULL),
(12, 8, 1, 7, NULL),
(13, 9, 1, 8, NULL),
(14, 9, 2, 6, NULL),
(15, 10, 1, 9, NULL),
(16, 10, 2, 7, NULL),
(17, 11, 1, 10, NULL),
(18, 11, 2, 8, NULL),
(19, 1, 3, 1, NULL),
(20, 5, 3, 2, NULL),
(21, 7, 3, 3, NULL),
(22, 9, 3, 4, NULL),
(23, 10, 3, 5, NULL),
(24, 2, 3, 6, NULL),
(25, 11, 3, 7, NULL),
(26, 3, 3, 8, NULL),
(27, 6, 1, 11, NULL),
(28, 6, 2, 9, NULL),
(29, 6, 3, 9, NULL);

-- Applications
DELETE FROM Applications;
INSERT INTO Applications (Id, Name, Implementation, Settings, ConfigContract, SyncLevel, Tags)
VALUES
(1, 'Sonarr', 'Sonarr', '{
  "prowlarrUrl": "http://${DOCKER_SUBNET}.15:${PORT_UI_PROWLARR}",
  "baseUrl": "http://${DOCKER_SUBNET}.24:${PORT_UI_SONARR}",
  "apiKey": "${API_KEY_SONARR}",
  "syncCategories": [
    5000,
    5010,
    5020,
    5030,
    5040,
    5045,
    5050,
    5090
  ],
  "animeSyncCategories": [
    5070
  ],
  "syncAnimeStandardFormatSearch": true,
  "syncRejectBlocklistedTorrentHashesWhileGrabbing": false
}', 'SonarrSettings', 2, '[]'),
(2, 'Radarr', 'Radarr', '{
  "prowlarrUrl": "http://${DOCKER_SUBNET}.15:${PORT_UI_PROWLARR}",
  "baseUrl": "http://${DOCKER_SUBNET}.22:${PORT_UI_RADARR}",
  "apiKey": "${API_KEY_RADARR}",
  "syncCategories": [
    2000,
    2010,
    2020,
    2030,
    2040,
    2045,
    2050,
    2060,
    2070,
    2080,
    2090
  ],
  "syncRejectBlocklistedTorrentHashesWhileGrabbing": false
}', 'RadarrSettings', 2, '[]'),
(3, 'Radarr-4k', 'Radarr', '{
  "prowlarrUrl": "http://${DOCKER_SUBNET}.15:${PORT_UI_PROWLARR}",
  "baseUrl": "http://${DOCKER_SUBNET}.23:${PORT_UI_RADARR4K}",
  "apiKey": "${API_KEY_RADARR4K}",
  "syncCategories": [
    2000,
    2010,
    2020,
    2030,
    2040,
    2045,
    2050,
    2060,
    2070,
    2080,
    2090
  ],
  "syncRejectBlocklistedTorrentHashesWhileGrabbing": false
}', 'RadarrSettings', 2, '[]'),
(4,'Sonarr 4K','Sonarr','{
  "prowlarrUrl": "http://${DOCKER_SUBNET}.15:${PORT_UI_PROWLARR}",
  "baseUrl": "http://${DOCKER_SUBNET}.25:${PORT_UI_SONARR4K}",
  "apiKey": "${API_KEY_SONARR4K}",
  "syncCategories": [
    5000,
    5010,
    5020,
    5030,
    5040,
    5045,
    5050,
    5090
  ],
  "animeSyncCategories": [
    5070
  ],
  "syncAnimeStandardFormatSearch": true,
  "syncRejectBlocklistedTorrentHashesWhileGrabbing": false
}','SonarrSettings',2,'[]');

-- Config
DELETE FROM Config;
INSERT INTO Config (Id, Key, Value)
VALUES
(1, 'plexclientidentifier', '196ae8ea-d1e6-4f71-97da-1e5a5cffe79a'),
(2, 'rijndaelpassphrase', 'd341a2f5-177b-4ccc-a9fd-3754e563d8ac'),
(3, 'hmacpassphrase', '872a3f63-9bb6-4232-a3ac-25015e5e3a60'),
(4, 'rijndaelsalt', 'c6c81e73-b6e9-42ba-be1e-3a39b86cd982'),
(5, 'hmacsalt', 'bd6d2631-9808-48a9-bc3f-1ff00fde45f4'),
(6, 'downloadprotectionkey', '124b74ef8b2a4ee08bc945260e57aee4'),
(7, 'shortdateformat', 'DD MMM YYYY'),
(8, 'longdateformat', 'dddd, D MMMM YYYY'),
(9, 'timeformat', 'HH:mm');

-- DownloadClients
DELETE FROM DownloadClients;
INSERT INTO DownloadClients (Id, Enable, Name, Implementation, Settings, ConfigContract, Priority, Categories)
VALUES
(2, 1, 'qBittorrent', 'QBittorrent', '{
  "host": "${DOCKER_SUBNET}.10",
  "port": ${PORT_UI_QBITTORRENT},
  "useSsl": false,
  "username": "admin",
  "password": "admin!",
  "category": "prowlarr",
  "priority": 0,
  "initialState": 0,
  "sequentialOrder": false,
  "firstAndLast": false,
  "contentLayout": 0
}', 'QBittorrentSettings', 1, '[]');

-- IndexerProxies
DELETE FROM IndexerProxies;
INSERT INTO IndexerProxies (Id, Name, Settings, Implementation, ConfigContract, Tags)
VALUES
(1, 'FlareSolverr', '{
  "host": "http://${DOCKER_SUBNET}.16:${PORT_SERVICE_FLARESOLVERR}/",
  "requestTimeout": 60
}', 'FlareSolverr', 'FlareSolverrSettings', '[1]');

-- Indexers are reconciled dynamically via /_setup/bash/sync_trackers.sh and /api/v1/indexer

-- ScheduledTasks
DELETE FROM ScheduledTasks;
INSERT INTO ScheduledTasks (Id, TypeName, "Interval", LastExecution, LastStartTime)
VALUES
(1, 'NzbDrone.Core.Messaging.Commands.MessagingCleanupCommand', 5, '2025-01-15 22:25:49.3456531Z', '2025-01-15 22:25:49.3405384Z'),
(2, 'NzbDrone.Core.Update.Commands.ApplicationUpdateCheckCommand', 360, '2025-01-15 21:03:50.7706118Z', '2025-01-15 21:03:50.3715602Z'),
(3, 'NzbDrone.Core.HealthCheck.CheckHealthCommand', 360, '2025-01-15 21:03:51.5120654Z', '2025-01-15 21:03:48.3552826Z'),
(4, 'NzbDrone.Core.Housekeeping.HousekeepingCommand', 1440, '2025-01-15 21:03:50.2562537Z', '2025-01-15 21:03:48.3692602Z'),
(5, 'NzbDrone.Core.History.CleanUpHistoryCommand', 1440, '2025-01-15 21:03:50.3648172Z', '2025-01-15 21:03:50.2943057Z'),
(6, 'NzbDrone.Core.IndexerVersions.IndexerDefinitionUpdateCommand', 1440, '2025-01-15 21:03:51.2813618Z', '2025-01-15 21:03:48.3773771Z'),
(7, 'NzbDrone.Core.Applications.ApplicationIndexerSyncCommand', 360, '2025-01-15 21:04:05.2422102Z', '2025-01-15 21:03:48.3823084Z'),
(8, 'NzbDrone.Core.Backup.BackupCommand', 10080, '2025-01-12 18:34:09.2724356Z', '2025-01-12 18:34:07.8904027Z');

-- Tags
DELETE FROM Tags;
INSERT INTO Tags (Id, Label)
VALUES
(1, 'flaresolverr');
