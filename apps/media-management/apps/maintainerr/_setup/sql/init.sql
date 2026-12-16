-- Settings for Jellyfin & Seerr
DELETE FROM settings;
INSERT INTO settings (id, clientId, applicationTitle, applicationUrl, apikey, seerr_url, locale, media_server_type, jellyfin_url, jellyfin_api_key, jellyfin_server_name, seerr_api_key, collection_handler_job_cron, rules_handler_job_cron, tautulli_url, tautulli_api_key) VALUES
(1, '4a7c22b5-ff4a-4e9c-a350-438b11bee4b3', 'Maintainerr', '${MM_HOST_IP}', '${API_KEY_MAINTAINERR}', 'http://${MS_HOST_IP}:${PORT_UI_SEERR}', 'en', 'jellyfin', 'http://${MS_HOST_IP}:${PORT_UI_JELLYFIN}', '${API_KEY_JELLYFIN}', '${MEDIA_SERVER_NAME}', '${API_KEY_SEERR}', '0 0-23/12 * * *', '0 0-23/8 * * *', NULL, NULL);

-- Radarr Configuration
DELETE FROM radarr_settings;
INSERT INTO radarr_settings (id, serverName, url, apiKey) VALUES
(1, 'Radarr', '${DOCKER_SUBNET}.22:${PORT_UI_RADARR}', '${API_KEY_RADARR}'),
(2, 'Radarr 4K', '${DOCKER_SUBNET}.23:${PORT_UI_RADARR4K}', '${API_KEY_RADARR4K}');

-- Sonarr Configuration
DELETE FROM sonarr_settings;
INSERT INTO sonarr_settings (id, serverName, url, apiKey) VALUES
(1, 'Sonarr', '${DOCKER_SUBNET}.24:${PORT_UI_SONARR}', '${API_KEY_SONARR}'),
(2, 'Sonarr 4K', '${DOCKER_SUBNET}.25:${PORT_UI_SONARR4K}', '${API_KEY_SONARR4K}');