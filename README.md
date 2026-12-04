# ungoogled-flake

Ungoogled Chromium with declarative instances and managed extensions.

## Usage

```nix
{
  inputs.ungoogled = {
    url = "github:lewelove/ungoogled-flake";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
```

```nix
{ inputs, pkgs, lib, ... }:
let
  extensions = inputs.ungoogled.lib.mkExtensions {
    inherit pkgs lib;

    settings = {
      ublock-origin = import ./ublock-settings.nix;
      sponsorblock.alreadyInstalled = true;
    };
  };
in
{
  imports = [ inputs.ungoogled.nixosModules.default ];

  chromium = {
    enable = true;

    instances.default = {
      extensions = [
        extensions.ublock-origin
        extensions.sponsorblock
      ];
    };

    instances.lan = { };
  };
}
```

## Outputs

| output | purpose |
| --- | --- |
| `nixosModules.default` | options, instance wrappers, managed policies, home-manager wiring |
| `lib.mkChromium` | `{ pkgs, lib } -> args -> package`, one wrapped browser |
| `lib.mkExtensions` | `{ pkgs, lib, settings ? {} } -> extension records` |
| `packages.<system>.<name>` | unpacked extension, `nix build .#ublock-origin` |
| `checks.<system>.<name>` | extension manifest validation; `ublock-user-filters` diffs the generated filter text |

## Extensions

Each `extensions/<name>/default.nix` takes `{ pkgs, lib, settings ? {} }` and returns:

| field | meaning |
| --- | --- |
| `name` | policy file stem, `<name>.json` under `/etc/chromium/policies/managed` |
| `version` | informational |
| `extension` | derivation whose outPath is the unpacked extension |
| `id` | extension ID the managed policy is keyed by, optional |
| `policy` | managed policy document, optional |
| `filters` | managed filter lines, one per line, optional |

Policies are collected from the instances' extensions automatically. Bare
packages are accepted too and load without a managed policy.

`lib.mkExtensions` accepts `settings.<name>` for extensions with knobs.

### uBlock Origin settings

All uBlock Origin settings are consumer-supplied; the flake has no defaults.

| setting | type | meaning |
| --- | --- | --- |
| `userFilters.sites` | attrs, domain to list of rule suffixes | Rules with the domain in front, one line each; omitted prints no site block |
| `userFilters.raw` | string or path | Filter text copied as-is, printed after the site block |
| `filterLists` | list of list IDs | Enabled filter lists; omitted leaves the profile's lists alone |
| `adminSettings` | attrs | Managed admin settings; omitted leaves them alone |

Omit `userFilters` and the profile's filters are left alone.

```nix
settings.ublock-origin = {
  userFilters = {
    sites = {
      "example.com" = [
        "##.ad"
        "#@#.ad"
      ];
      "example.org" = [ "###banner:style(display: none !important)" ];
    };
    raw = ./my-filters.txt;
  };

  filterLists = [
    "user-filters"
    "ublock-filters"
  ];
};
```

The result is the content of the "My filters" pane:

```text
! Managed by Nix: edits in this pane are overwritten on next start

!! userFilters.sites

example.com##.ad
example.com#@#.ad

example.org###banner:style(display: none !important)

!! userFilters.raw

! my filters
||tracker.example^$script
```

The managed policy replaces the whole "My filters" pane, so anything typed
in the uBO dashboard is lost on the next start. Rules without a single
domain, such as `||tracker.example^`, belong in `raw`.

### SponsorBlock settings

Any key in SponsorBlock's managed schema, e.g.
`settings.sponsorblock = { alreadyInstalled = true; };`.
