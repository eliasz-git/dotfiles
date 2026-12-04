{ pkgs, lib, ... }:

{
  # ── Linux-only packages ──
  # Imported by desktop and any Linux host that wants the full TUI stack.
  # Headless minis do NOT import this — they get programs.nix (common) only.
  home.packages = with pkgs; lib.optionals stdenv.hostPlatform.isLinux [
    # Email TUI
    neomutt aerc
    # Chat
    weechat discordo
    # RSS
    newsboat
    # Notes / Markdown
    glow zk nb mdcat
    # Terminal browsers
    w3m lynx elinks browsh
    # Editors
    helix micro
    # Encryption / auth
    veracrypt keepassxc yubioath-flutter gurk-rs
    # Fun TUI (cmatrix, cbonsai, pipes)
    cmatrix cbonsai pipes
  ];
}
