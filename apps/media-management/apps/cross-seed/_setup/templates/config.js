// cross-seed configuration template
module.exports = {
  apiKey: "${API_KEY_CROSS_SEED}",
  action: "inject",
  useClientTorrents: true,
  torrentClients: ["qbittorrent:http://${DOCKER_SUBNET}.10:${PORT_UI_QBITTORRENT}"],
  torznab: ${TORZNAB_URLS},
  sonarr: [
    "http://${DOCKER_SUBNET}.24:${PORT_UI_SONARR}/?apikey=${API_KEY_SONARR}",
    "http://${DOCKER_SUBNET}.25:${PORT_UI_SONARR4K}/?apikey=${API_KEY_SONARR4K}"
  ],
  radarr: [
    "http://${DOCKER_SUBNET}.22:${PORT_UI_RADARR}/?apikey=${API_KEY_RADARR}",
    "http://${DOCKER_SUBNET}.23:${PORT_UI_RADARR4K}/?apikey=${API_KEY_RADARR4K}"
  ],
  linkDirs: ["/data/cross-seed"],
  linkType: "hardlink",
  linkCategory: "cross-seed",
  matchMode: "safe",
  skipRecheck: true,
  includeSingleEpisodes: false,
  rssCadence: "30 minutes",
  searchCadence: "1 day",
  excludeOlder: "2 weeks",
  excludeRecentSearch: "3 days",
  host: "0.0.0.0",
  port: 2468
};
