{ stdenv, fetchFromGitHub, lib, pam, makeWrapper }:

let
  version = "2.0.2";
in
stdenv.mkDerivation rec {
  pname = "lidm";
  inherit version;

  src = fetchFromGitHub {
    owner = "javalsai";
    repo = "lidm";
    rev = "v${version}";
    sha256 = "0irqxfaw5ghpk9mmq0x1qxfrinrrx3m1q9gix8x645cyhv56ya19";
  };

  nativeBuildInputs = [ makeWrapper ];
  buildInputs = [ pam ];

  # Tell lidm where to look for sessions so it finds the Mango wayland
  # session desktop file. /run/current-system/sw/share is read-only (nix
  # store), so use /etc/lidm which the NixOS module populates via
  # environment.etc. The paths must be C string literals (see
  # src/sessions.c). Because stdenv runs the compile through a shell,
  # backslash-escaped quotes are needed so literal `"` reach gcc.
  CPPFLAGS = [
    "-DSESSIONS_XSESSIONS=\\\"/etc/lidm/xsessions\\\""
    "-DSESSIONS_XSESSIONS_LOCAL=\\\"/etc/lidm/xsessions\\\""
    "-DSESSIONS_WAYLAND=\\\"/etc/lidm/wayland-sessions\\\""
    "-DSESSIONS_WAYLAND_LOCAL=\\\"/etc/lidm/wayland-sessions\\\""
  ];

  # stdenv.cc is a directory containing bin/gcc (see the gcc-wrapper output
  # layout); passing the directory itself as CC fails with "Is a directory".
  buildPhase = ''
    make $buildFlags CC="${stdenv.cc}/bin/gcc"
  '';

  installPhase = ''
    make install PREFIX= DESTDIR=$out
  '';

  # Don't ship the default /etc/lidm.ini as a package file — the NixOS module
  # owns /etc/lidm.ini via environment.etc so it's editable and theme-managed.
  postInstall = ''
    rm -f $out/etc/lidm.ini
  '';

  meta = with lib; {
    description = "Light, colorful, customizable TUI display manager";
    homepage = "https://github.com/javalsai/lidm";
    license = licenses.gpl3Only;
    platforms = platforms.linux;
  };
}
