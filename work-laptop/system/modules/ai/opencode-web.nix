# Nixpkgs builds OpenCode with --skip-web-ui, so serve a locally built
# packages/desktop/apps/web bundle through OPENCODE_WEB_DIR instead.
{ config, ... }:
let
  home = config.home-manager.users.nikolai.home.homeDirectory;
in
{
  home-manager.users.nikolai.systemd.user.services.opencode-web.Service.Environment = [
    "OPENCODE_WEB_DIR=${home}/.local/share/opencode/web/2.6.7"
  ];
}
