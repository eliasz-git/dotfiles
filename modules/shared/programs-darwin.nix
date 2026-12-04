{ pkgs, lib, ... }:

{
  # ── Darwin-only packages ──
  # Imported by hosts/darwin/home.nix alongside programs.nix (common).
  # Add macOS-specific Home Manager packages here as needed.
  home.packages = with pkgs; lib.optionals stdenv.hostPlatform.isDarwin [
  ];
}
