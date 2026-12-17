{
  pkgs,
  lib,
  settings ? { },
}:

{
  sponsorblock = import ./sponsorblock {
    inherit pkgs lib;
    settings = settings.sponsorblock or { };
  };

  youtube-theater = import ./youtube-theater { inherit pkgs lib; };
}
