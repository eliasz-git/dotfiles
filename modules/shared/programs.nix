{ pkgs, lib, ... }:

{
  # ── Common packages — every host (minis + darwin + desktop) ──
  home.packages = with pkgs; [
    # Core CLI
    eza bat fzf zoxide ripgrep fastfetch yq tree yazi btop nano
    # Core utilities
    curl wget git htop tmux bottom lazydocker
    # Dev tools
    gh lazygit delta python312 nodejs_22 go rustup uv
    # Networking
    wakeonlan wireguard-tools nmap tcpdump mtr speedtest-cli
    # Media / compression
    ffmpeg mediainfo p7zip unzip unrar gzip bzip2 xz zip syncthing
    # Disk tools (useful on headless servers too)
    duf dust ncdu
    # YubiKey CLI (SSH auth on minis + macOS)
    yubikey-manager
  ];
}
