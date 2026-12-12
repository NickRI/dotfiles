# Strata engine for Qwen3.8-Flash-Next: the runtime run config, the deployed
# /etc/strata copy and the /var/lib/llama-swap/strata symlinks.
{ pkgs, lib, ... }:
let
  ctx = import ./context.nix { inherit pkgs lib; };
in
{
  # Run configs live in the dotfiles repo; /etc/strata is the deployed copy
  # and the paths the strata dir and llama-swap use are symlinks to it.
  environment.etc = {
    "strata/strata-iq2_xs.json".source = pkgs.writeText "strata-iq2_xs.json" (
      builtins.toJSON (
        ctx.runConfig {
          inherit (ctx.qwen38) context kv vision;
          file = ../../../../shared/files/strata/strata-iq2_xs.json;
        }
      )
    );
  };

  systemd.tmpfiles.rules = [
    # Manual test runs (as nikolai) must not leave logs the service cannot append to.
    "f ${ctx.strataDir}/strata-iq2_xs.log 0664 llama-swap users -"
    "L+ ${ctx.strataDir}/strata-iq2_xs.json - - - - /etc/strata/strata-iq2_xs.json"
  ];
}
