{
  pkgs,
  lib,
  settings ? { },
}:
let
  version = "1.75.0";

  banner = "! Managed by Nix: edits in this pane are overwritten on next start";

  userFilters = settings.userFilters or { };

  userFiltersOk = builtins.isAttrs userFilters;

  sites = if userFiltersOk then userFilters.sites or { } else { };

  raw = if userFiltersOk then userFilters.raw or null else null;

  trimTrailingEmpty =
    lines:
    if lines == [ ] then
      [ ]
    else if lib.last lines == "" then
      trimTrailingEmpty (lib.init lines)
    else
      lines;

  rawTypeOk = raw == null || builtins.isPath raw || builtins.isString raw;

  rawLines =
    if rawTypeOk && raw != null then
      trimTrailingEmpty (lib.splitString "\n" (if builtins.isPath raw then builtins.readFile raw else raw))
    else
      [ ];

  groups = lib.filter (group: group != [ ]) (
    lib.mapAttrsToList (site: rules: map (rule: site + rule) rules) sites
  );

  section =
    header: lines:
    lib.optionals (lines != [ ]) ([ header "" ] ++ lines);

  sections = [
    (section "!! userFilters.sites" (lib.concatLists (lib.intersperse [ "" ] groups)))
    (section "!! userFilters.raw" rawLines)
  ];

  filterLines =
    [ banner ]
    ++ lib.optionals (sections != [ ]) ([ "" ] ++ lib.concatLists (lib.intersperse [ "" ] sections));

  badRule = rule: !(builtins.isString rule) || !(lib.hasPrefix "#" rule) || lib.hasInfix "\n" rule;

  badKey = key: builtins.match "[^[:space:]]+" key == null;

  problems =
    lib.optionals (!userFiltersOk) [
      "userFilters must be an attrset with sites or raw; a string or a list of lines is no longer accepted"
    ]
    ++ lib.optionals (!rawTypeOk) [
      "userFilters.raw must be a string or a path: ${builtins.toJSON raw}"
    ]
    ++ map (key: "site name must not be empty and must not contain spaces: ${builtins.toJSON key}") (
      lib.filter badKey (lib.attrNames sites)
    )
    ++ lib.concatLists (
      lib.mapAttrsToList (
        site: rules:
        map (rule: "site ${site}: rule must start with \"#\" and must fit on one line: ${builtins.toJSON rule}") (
          lib.filter badRule rules
        )
      ) sites
    );

  adminSettingsPolicy = lib.optionalAttrs (settings ? adminSettings) {
    adminSettings = builtins.toJSON settings.adminSettings;
  };

  toOverwrite =
    lib.optionalAttrs (settings ? filterLists) {
      inherit (settings) filterLists;
    }
    // lib.optionalAttrs (settings ? userFilters) {
      filters = filterLines;
    };

  managedSettings = adminSettingsPolicy // lib.optionalAttrs (toOverwrite != { }) {
    inherit toOverwrite;
  };

  chromiumExtension = pkgs.stdenv.mkDerivation {
    pname = "ublock-origin";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://github.com/gorhill/uBlock/releases/download/${version}/uBlock0_${version}.chromium.zip";
      hash = "sha256-OTz5VwnRB01AIpcOkBTkNDlcU6giOH8eJfQ76Xz0tYI=";
    };

    nativeBuildInputs = [ pkgs.unzip ];
    unpackPhase = "unzip $src -d .";

    installPhase = ''
      runHook preInstall

      mkdir -p $out
      cp -r uBlock0.chromium/* $out/

      substituteInPlace $out/js/vapi-background.js \
        --replace-fail \
          "bin = await vAPI.storage.get('cachedManagedStorage') || {};" \
          "bin = {};"

      runHook postInstall
    '';
  };

  chromiumExtensionId =
    let
      hex = builtins.substring 0 32 (builtins.hashString "sha256" "${chromiumExtension}");

      hexDigit =
        c:
        builtins.head (
          builtins.filter (i: builtins.substring i 1 "0123456789abcdef" == c) (builtins.genList (i: i) 16)
        );
    in
    builtins.concatStringsSep "" (
      builtins.genList (
        i: builtins.substring (hexDigit (builtins.substring i 1 hex)) 1 "abcdefghijklmnop"
      ) 32
    );

  policy =
    if problems != [ ] then
      throw "ublock-origin: invalid userFilters:\n  - ${lib.concatStringsSep "\n  - " problems}"
    else {
      "3rdparty".extensions.${chromiumExtensionId} = managedSettings;
    };
in
{
  name = "ublock-origin";
  inherit version;

  extension = chromiumExtension;
  id = chromiumExtensionId;
  filters = if settings ? userFilters then filterLines else null;
  inherit policy;
}
