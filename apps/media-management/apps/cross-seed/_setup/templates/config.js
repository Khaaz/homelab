// cross-seed configuration template
module.exports = {
  apiKey: "${API_KEY_CROSS_SEED}",
  action: "inject",
  useClientTorrents: true,
  torrentClients: ["qbittorrent:http://${DOCKER_SUBNET}.10:${PORT_UI_QBITTORRENT}"],
  torznab: ${TORZNAB_URLS},
  sonarr: [
    "http://${DOCKER_SUBNET}.24:8989/?apikey=${API_KEY_SONARR}",
    "http://${DOCKER_SUBNET}.25:8989/?apikey=${API_KEY_SONARR4K}"
  ],
  radarr: [
    "http://${DOCKER_SUBNET}.22:7878/?apikey=${API_KEY_RADARR}",
    "http://${DOCKER_SUBNET}.23:7878/?apikey=${API_KEY_RADARR4K}"
  ],
  linkDirs: ["/data/cross-seed"],
  linkType: "hardlink",
  linkCategory: "cross-seed",
  matchMode: "partial",
  skipRecheck: false,
  includeSingleEpisodes: true,
  rssCadence: "30 minutes",
  searchCadence: "1 day",
  excludeOlder: "10 weeks",
  excludeRecentSearch: "3 weeks",
  host: "0.0.0.0",
  port: 2468
};
