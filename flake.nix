{
  description = "Multi-system nix configuration — Tundra Dark";

  inputs = {
    # Determinate Systems flakehub weekly — rolling nixpkgs with binary
    # substitutes always available via cache.flakehub.com. Avoids the
    # hours-long from-source rebuilds that happen when nixos-unstable moves
    # faster than its binary cache publishes substitutes.
    nixpkgs.url           = "github:NixOS/nixpkgs/nixos-unstable";
    darwin.url            = "github:LnL7/nix-darwin/master";
    darwin.inputs.nixpkgs.follows = "nixpkgs";
    home-manager.url      = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Zen Browser — community flake
    zen-browser = { url = "github:0xc000022070/zen-browser-flake"; };
    zen-browser.inputs.nixpkgs.follows = "nixpkgs";

    # niri — provides the home-manager `programs.niri.settings` option used by
    # hosts/laptop/home.nix (the laptop). Without it that host cannot evaluate.
    niri.url = "github:sodiboo/niri-flake";
    niri.inputs.nixpkgs.follows = "nixpkgs";

    # Mango — dwl-based Wayland compositor for the desktop host. The flake
    # ships both the NixOS module (programs.mango) and the home-manager module
    # (wayland.windowManager.mango, used by hosts/desktop/home.nix); nixpkgs
    # does not provide the home-manager side.
    mango.url = "github:mangowm/mango";
    mango.inputs.nixpkgs.follows = "nixpkgs";

    # Mangobar — the status bar that talks to Mango over IPC. Its flake
    # exports the package plus a home-manager module (services.mangobar).
    mangobar.url = "github:mangowm/mangobar";
    mangobar.inputs.nixpkgs.follows = "nixpkgs";

    # agenix — encrypted secrets. Used via agenix.decipher in
    # modules/shared/secrets.nix, which is pure Nix, so one code path covers
    # nix-darwin, NixOS, and standalone home-manager hosts.
    agenix.url = "github:ryantm/agenix";

    # Second, independently-pinned nixpkgs for packages that need to be newer
    # than the main lock (currently just tailscale). Pinned to master so we get
    # the newest packaged tailscale (1.104.6; upstream 1.104.7 is not in
    # nixpkgs yet). Kept separate so the main system closure stays on the
    # known-good lock revision.
    nixpkgs-latest.url = "github:NixOS/nixpkgs/master";
  };

  outputs = { self, nixpkgs, nixpkgs-latest, darwin, home-manager, zen-browser, niri, mango, mangobar, agenix, ... }:
  let
    darwinSystem   = "aarch64-darwin";
    linuxSystem    = "x86_64-linux";

    # ltrace 0.7.91 runs a dejagnu suite in its checkPhase that fails 15 tests
    # on Linux — the ptrace and ASLR expectations are sensitive to the build
    # environment. Because nixpkgs CI hits the same failures, no output is
    # published to cache.nixos.org, so anything depending on ltrace compiles it
    # from source and then fails on the test suite. The package itself builds
    # and works; only the suite is at fault. Drop this once nixpkgs fixes it.
    #
    # Python packages whose own test suites break the build in CI even though
    # the packages themselves compile and work. Their checkPhase is skipped
    # until nixpkgs fixes or stabilises the tests:
    #  - pyopenjtalk-plus 0.4.1-post9: one test expects "must be str" but the
    #    interpreter now says "Expected str, got int". calibre pulls it in
    #    through piper-tts, which broke the laptop's Home Manager generation.
    #  - pyrate-limiter 4.5.0: test_limiter_async_factory_get asserts on timing
    #    (assert 300 <= 270) and fails on a loaded runner. lutris reaches it
    #    through moddb, which made the desktop build fail intermittently.
    overlays = [
      (final: prev: {
        ltrace = prev.ltrace.overrideAttrs (_: { doCheck = false; });

        # calibre 9.16.0 runs its own test_build suite as an install check; one
        # test (test_speech_dispatcher) fails because the speechd Python module
        # is not importable in the build sandbox. 672 of 673 other tests pass
        # and the package builds. Only the laptop installs it.
        calibre = prev.calibre.overrideAttrs (_: { doInstallCheck = false; });

        # termusic 0.13.2 compiles on darwin but one test
        # (new_database::artist_ops::tests::delete_unreferenced_albums) panics
        # with an assertion failure; 101 of 102 tests pass and the package
        # itself builds. Skip the checkPhase until upstream fixes it.
        termusic = prev.termusic.overrideAttrs (_: { doCheck = false; });

        # yt-dlp propagates unversioned python3 (3.14) via
        # buildPythonApplication; that conflicts with python312 (3.12) from
        # modules/shared/orthodox.nix (bin/idle collision in buildEnv).
        # yt-dlp bakes its python shebang at build time, so runtime does not
        # need python on PATH.
        yt-dlp = prev.yt-dlp.overrideAttrs (oldAttrs: {
          propagatedBuildInputs = builtins.filter
            (p: p.drvPath != prev.python3.drvPath)
            (oldAttrs.propagatedBuildInputs or []);
        });

        pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
          (pyFinal: pyPrev:
            prev.lib.genAttrs
              (builtins.filter (n: pyPrev ? ${n}) [ "pyopenjtalk-plus" "pyrate-limiter" ])
              (n: pyPrev.${n}.overridePythonAttrs (_: { doCheck = false; })))
        ];

        # LiDM — lightweight TUI display manager, not packaged in nixpkgs.
        # Built from the local pkgs/lidm derivation.
        lidm = final.callPackage ./pkgs/lidm { };

        # Ghostty terminfo — so xterm-ghostty is known on remote hosts and
        # SSH doesn't warn "can't find terminal definition for xterm-ghostty".
        ghostty-terminfo = final.callPackage ./pkgs/ghostty-terminfo { };
      })
    ];

    darwinPkgs     = import nixpkgs { system = darwinSystem; config.allowUnfree = true; inherit overlays; };
    linuxPkgs      = import nixpkgs { system = linuxSystem;  config.allowUnfree = true; inherit overlays; };
    unstablePkgs   = linuxPkgs;

    # Tailscale from the newer nixpkgs pin (binary-cache warm via mini2).
    latestTailscale = nixpkgs-latest.legacyPackages.${linuxSystem}.tailscale;

    # patchelf 0.15.2 source patches fail to apply on mini1's Haswell host.
    # Skip them so nixos-rebuild can proceed (transient nixpkgs issue).
    mini1Pkgs = import nixpkgs {
      system = linuxSystem;
      config.allowUnfree = true;
      overlays = [
        (self: super: {
          patchelf = super.patchelf.overrideAttrs (old: {
            patches  = [ ];
            dontPatch = true;
          });

          # tzdata 2026f checkPhase (zdump across all timezones) fails to build
          # from source on mini1's Haswell host. Skip the check so the
          # nixos-rebuild evaluation can proceed (transient nixpkgs issue).
          tzdata = super.tzdata.overrideAttrs (old: {
            doCheck = false;
          });

          # Ghostty terminfo — so xterm-ghostty is known on mini1
          ghostty-terminfo = self.callPackage ./pkgs/ghostty-terminfo { };
        })
      ];
    };
  in {

    # ── macOS M2 ──────────────────────────────────────────────────
    darwinConfigurations.macbook = darwin.lib.darwinSystem {
      system  = darwinSystem;
      pkgs    = darwinPkgs;

      modules = [
        ./hosts/darwin/configuration.nix
        home-manager.darwinModules.home-manager
        {
          home-manager.useGlobalPkgs   = true;
          home-manager.useUserPackages = true;
          home-manager.sharedModules   = [ agenix.homeManagerModules.default ];
          home-manager.users.elias     = import ./hosts/darwin/home.nix;
        }
      ];
    };

    # ── NixOS (systemd) ───────────────────────────────────────────
    nixosConfigurations.laptop = nixpkgs.lib.nixosSystem {
      system  = linuxSystem;
      pkgs    = linuxPkgs;

      modules = [
        ./hosts/laptop/configuration.nix
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs           = true;
          home-manager.useUserPackages         = true;
          home-manager.backupFileExtension     = "backup";
          # `programs.niri.settings` / `config.lib.niri` (used by hosts/laptop/home.nix).
          # Config-only module: the niri binary still comes from nixpkgs via
          # programs.niri.enable in configuration.nix.
          home-manager.sharedModules           = [
            niri.homeModules.config
            agenix.homeManagerModules.default
          ];
          home-manager.extraSpecialArgs        = { inherit zen-browser; };
          home-manager.users.elias            = import ./hosts/laptop/home.nix;
        }
      ];
    };

    # ── Homelab: headless NixOS minis (Tailscale, Docker) ────────────
    #  mini1 — HP ProDesk 600 G1 DM (i3-4160T) — infra, 192.168.1.75
    #  mini2 — HP ProDesk 405 G4 DM (R5 PRO 2400GE) — media, 192.168.1.76
    nixosConfigurations.mini1 = nixpkgs.lib.nixosSystem {
      system = linuxSystem;
      pkgs   = mini1Pkgs;

      modules = [
        ./hosts/mini/1/configuration.nix
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs       = true;
          home-manager.useUserPackages     = true;
          home-manager.backupFileExtension = "backup";
          home-manager.sharedModules        = [ agenix.homeManagerModules.default ];
          home-manager.users.elias         = import ./hosts/mini/1/home.nix;
        }
      ];
    };
    nixosConfigurations.mini2 = nixpkgs.lib.nixosSystem {
      system = linuxSystem;
      pkgs   = unstablePkgs;

      modules = [
        ./hosts/mini/2/configuration.nix
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs       = true;
          home-manager.useUserPackages     = true;
          home-manager.backupFileExtension = "backup";
          home-manager.sharedModules        = [ agenix.homeManagerModules.default ];
          home-manager.users.elias         = import ./hosts/mini/2/home.nix;
        }
      ];
    };

    # ── DESKTOP (formerly Gaming PC) ───────────────────────────
    nixosConfigurations.desktop = nixpkgs.lib.nixosSystem {
      system = linuxSystem;
      pkgs = linuxPkgs;

      modules = [
        ./hosts/desktop/configuration.nix
        # NixOS module for Mango: programs.mango (portals, xwayland, session
        # entry, polkit). This is pinned ahead of any nixpkgs copy via the
        # flake's own disabledModules.
        mango.nixosModules.mango
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.backupFileExtension = "backup";
          # `wayland.windowManager.mango` (settings/autostart_sh/systemd) and
          # `services.mangobar` (the Mango status bar) come from their flakes.
          home-manager.sharedModules        = [
            mango.hmModules.mango
            mangobar.homeManagerModules.default
            agenix.homeManagerModules.default
          ];
          home-manager.extraSpecialArgs = { inherit zen-browser mangobar; };
          home-manager.users.elias = import ./hosts/desktop/home.nix;
        }
      ];
    };

    # mini2 — HP ProDesk 405 G4 DM — desktop + gaming (AMD Vega)
    homeConfigurations.mini2 = home-manager.lib.homeManagerConfiguration {
      pkgs = linuxPkgs;
      modules = [
        ./hosts/mini/2/home.nix
        agenix.homeManagerModules.default
      ];
    };

    # ── Standalone Home Manager fallbacks ─────────────────────────
    # These are user-environment outputs only; they are not NixOS systems and
    # do not replace the mini1/mini2 system outputs above.
    homeConfigurations.mini1 = home-manager.lib.homeManagerConfiguration {
      pkgs = unstablePkgs;
      modules = [
        ./hosts/mini/1/home.nix
        agenix.homeManagerModules.default
      ];
    };

  };
}
