{
  pkgs,
  lib,
  modulesPath,
  nixos-hardware,
  ...
}:
let
  debug-tools = import ../tools/debug-tools/amd.nix {
    inherit pkgs;
    inherit lib;
  };
in
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
    nixos-hardware.nixosModules.framework-amd-ai-300-series
  ];

  environment.systemPackages = [
    debug-tools
    pkgs.llama-cpp-rocm
  ];

  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "usbhid"
  ];

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      rocmPackages.clr
      rocmPackages.clr.icd
    ];
  };

  boot.kernelPackages = pkgs.linuxPackages_latest;

  # The MediaTek MT7925 Bluetooth controller can enter a zombie state
  # (ACL packets for unknown connection handles, WMT timeouts, firmware
  # coredumps) and corrupt HID report descriptors. Disable btusb
  # autosuspend, rebind the driver after resume, and watch the kernel
  # log so the controller is rebound automatically if it happens anyway.
  boot.extraModprobeConfig = ''
    options btusb enable_autosuspend=0
  '';

  powerManagement.resumeCommands = ''
    ${pkgs.kmod}/bin/modprobe -r btusb btmtk 2>/dev/null || true
    sleep 2
    ${pkgs.kmod}/bin/modprobe btusb btmtk
    sleep 2
    ${pkgs.systemd}/bin/systemctl restart bluetooth.service || true
  '';

  systemd.services.mt7925-bt-watchdog = {
    description = "Recover MediaTek MT7925 Bluetooth controller from zombie state";
    wantedBy = [ "multi-user.target" ];
    after = [
      "bluetooth.service"
      "systemd-journald.service"
    ];
    path = [
      pkgs.bluez
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.kmod
      pkgs.systemd
    ];
    script = ''
      last_check=$(date +%s)
      dead_since=0
      last_recovery=0

      while true; do
        sleep 15
        now=$(date +%s)
        zombie=0

        if journalctl -k --since "@$last_check" --until "@$now" -o cat 2>/dev/null | grep -qE 'ACL packet for unknown connection handle|Mediatek coredump|start background scanning failed: -16|Opcode 0x2041 failed: -16'; then
          zombie=1
        fi
        last_check=$now

        if bluetoothctl info DD:9B:63:2A:ED:D8 2>/dev/null | grep -q 'Connected: yes' &&
           ! grep -q 'Pebble K380s' /proc/bus/input/devices 2>/dev/null; then
          if [ "$dead_since" -eq 0 ]; then
            dead_since=$now
          elif [ $((now - dead_since)) -ge 30 ]; then
            zombie=1
          fi
        else
          dead_since=0
        fi

        if [ "$zombie" -eq 1 ] && [ $((now - last_recovery)) -ge 60 ]; then
          last_recovery=$now
          dead_since=0
          echo "MT7925 Bluetooth zombie state detected, rebinding controller"
          modprobe -r btusb btmtk 2>/dev/null || true
          sleep 2
          modprobe btusb btmtk || true
          systemctl restart bluetooth || true
          sleep 10
          last_check=$(date +%s)
        fi
      done
    '';
    serviceConfig = {
      Type = "simple";
      Restart = "always";
      RestartSec = 10;
    };
  };
}
