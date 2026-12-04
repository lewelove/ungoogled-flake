{
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    {
      self,
      nixpkgs,
    }:
    let
      systems = [ "x86_64-linux" ];

      eachSystem = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      nixosModules.default = import ./module/default.nix;

      lib.mkChromium =
        { pkgs, lib }:
        import ./module/wrapper.nix { inherit pkgs lib; };

      lib.mkExtensions =
        {
          pkgs,
          lib,
          settings ? { },
        }:
        import ./extensions { inherit pkgs lib settings; };

      packages = eachSystem (
        pkgs:
        nixpkgs.lib.mapAttrs (_: extension: extension.extension) (
          self.lib.mkExtensions {
            inherit pkgs;
            lib = pkgs.lib;
          }
        )
      );

      checks = eachSystem (
        pkgs:
        let
          lib = pkgs.lib;

          ublock = (self.lib.mkExtensions {
            inherit pkgs lib;
            settings.ublock-origin.userFilters = {
              sites = {
                "example.com" = [
                  "##.ad"
                  "#@#.ad"
                ];
                "example.org" = [ "###banner:style(display: none !important)" ];
                "empty.example" = [ ];
              };
              raw = ''
                ! hand written
                ||tracker.example^$script
              '';
            };
          }).ublock-origin;

          expectedFilters = pkgs.writeText "expected-user-filters" ''
            ! Managed by Nix: edits in this pane are overwritten on next start

            !! userFilters.sites

            example.com##.ad
            example.com#@#.ad

            example.org###banner:style(display: none !important)

            !! userFilters.raw

            ! hand written
            ||tracker.example^$script
          '';

          actualFilters = pkgs.writeText "actual-user-filters" (
            lib.concatStringsSep "\n" ublock.filters + "\n"
          );
        in
        nixpkgs.lib.mapAttrs'
          (
            name: extension:
            nixpkgs.lib.nameValuePair name (
              pkgs.runCommand "check-${name}-${extension.version}" { } ''
                ${pkgs.jq}/bin/jq -e .manifest_version ${extension.extension}/manifest.json > /dev/null
                touch $out
              ''
            )
          )
          (
            self.lib.mkExtensions {
              inherit pkgs;
              lib = pkgs.lib;
            }
          )
        // {
          ublock-user-filters = pkgs.runCommand "check-ublock-user-filters" { } ''
            ${pkgs.diffutils}/bin/diff -u ${expectedFilters} ${actualFilters}
            touch $out
          '';
        }
      );
    };
}
