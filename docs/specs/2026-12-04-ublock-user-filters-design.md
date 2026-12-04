# uBO user filters: per-site map

## Intent

Today `settings.ublock-origin.userFilters` is one blob of text (a string, a
path, or a list of lines). Rules for the same site end up scattered through
it, and the domain is typed on every line. We want to write the rules next
to the site they belong to:

```nix
"example.com" = [ "##.ad" "#@#.ad" ];
```

and let Nix build the text that goes into uBO's "My filters" pane.

## Goals

- One Nix expression per site, rules listed under it.
- The domain written once, not once per rule.
- Hand-written and pasted text still supported, in the same option.
- Stable output: same input gives the same text on any machine, in any Nix
  version.

## Non-goals

- No parsing, sorting or rewriting of existing filter text.
- No per-site comments in the output.
- No rule that targets several domains from one expression. A comma key is
  not rejected, but it is not a feature.
- No change to `filterLists` or `adminSettings`.

## Constraints found

- `toOverwrite.filters` *wholly replaces* the "My filters" pane. uBO has no
  managed append for filters; `toAdd` supports only `trustedSiteDirectives`.
  So anything typed in the dashboard is lost on the next start. The output
  says so on the first line.
- A cosmetic filter's domain also matches its subdomains:
  `example.com##.x` hides on `www.example.com` too. A site key therefore
  covers that site's subdomains.
- Nix sorts attribute names, so site groups always come out A→Z. Author
  order is not possible with an attrset.

## Approaches

- **A. Suffix-only map, the key is the domain.** *(picked)*
  `"example.com" = [ "##.ad" ]`. Shortest to write, no repetition,
  one meaning. Lines without a single domain go in `raw`.
- **B. Full lines in the map, the key only groups them.** Flexible, but the
  domain is repeated on every line and a mismatch between key and line
  fails silently.
- **C. Hybrid: prefix by default, verbatim when the string starts with a
  known marker.** Covers everything in one place, but the detection is
  guessing, and a rule that trips it fails in a confusing way.

## Interface

```nix
settings.ublock-origin.userFilters = {
  sites = { "<domain>" = [ "<suffix>" ... ]; };
  raw = <string | path>;
};
```

- `sites`: attrset of domain to list of rule suffixes. Each line is
  `key + suffix`, e.g. `example.com` plus `##.ad`.
- `raw`: text or a path to a text file, printed as-is at the end.
- Both keys are optional. `userFilters` itself is optional; when omitted,
  the profile's filters are left alone, as today.
- Breaking change: a string or a path moves to `raw`. The list-of-lines
  form is gone. No shorthand for the old shape is kept, so the type has
  one meaning, and a `userFilters` that is not an attrset is an error, not
  an empty pane.

## Output layout

Input:

```nix
userFilters = {
  sites = {
    "example.com" = [ "##.ad" "#@#.ad" ];
    "example.org" = [ "###banner:style(display: none !important)" ];
    "example.net" = [ "##.ad-slot" "###promo" ];
  };
  raw = ./my-filters.txt;
};
```

Output, which is the content of the "My filters" pane:

```text
! Managed by Nix: edits in this pane are overwritten on next start

!! userFilters.sites

example.com##.ad
example.com#@#.ad

example.net##.ad-slot
example.net###promo

example.org###banner:style(display: none !important)

!! userFilters.raw

! my hand written stuff
||tracker.example^$script
```

Layout rules:

- Banner line first, then one blank line.
- `!! userFilters.sites` header and one blank line, only when `sites` is
  not empty.
- One group per site, A→Z. Rules keep the order they were written in,
  because `:style()` overrides and scriptlets can depend on order.
- One blank line between groups.
- `!! userFilters.raw` header and one blank line, only when `raw` is not
  empty.
- `raw` lines are copied as-is: its comments and its blank lines stay.
  Only blank lines at the very end are dropped.
- No trailing blank line. When nothing follows the banner, the blank line
  after it is dropped too, so an empty `userFilters` prints the banner
  alone.
- A site with an empty list prints nothing, so no stray blank lines.

The pane is delivered as the `toOverwrite.filters` array of strings, one
string per line, empty string for a blank line.

## Validation

- `userFilters` must be an attrset. A string or a list of lines is
  rejected, so a config that was not migrated cannot quietly produce an
  empty pane.
- A site key must not be empty and must not contain whitespace.
- Every rule suffix must start with `#`, the marker for uBO's cosmetic
  filters (`##`, `#@#`, `#?#`, `#$#`, `#%#`, and their `@` variants). This
  catches `".ad"` written where `"##.ad"` was meant, which would otherwise
  block nothing and fail silently.
- No rule may contain a newline, so one string cannot smuggle in extra
  filter lines.

## Left to the builder

- Where the join lives: `extensions/ublock-origin/default.nix` keeps the
  policy assembly; the layout code goes next to it.
- The joined text is exposed as `filters` on the extension record, so a
  consumer can reuse the same lines without reaching into the policy
  document. The uBO check reads it, and so does the Firefox wrapper in the
  consumer repo.
- README update: the settings table and the `userFilters` example.
