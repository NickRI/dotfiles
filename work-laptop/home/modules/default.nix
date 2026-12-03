{ ... }@args:

{
  imports = [
    ../../../shared/home/autostart.nix
    ../../../shared/home/shell.nix
    (import ../../../shared/home/sops.nix (
      args
      // {
        sops-file = "work-laptop.yaml";
      }
    ))
    ./mime.nix # need to include first than gnome to correct override
    ./gnome.nix
    ./flatpak.nix
    ./golang.nix
    ./rust.nix
    ./vscodium.nix
    ./vpn.nix
    ./email.nix
    ./sync.nix
  ];
}
