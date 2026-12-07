# Contract: Theme

`services/Theme.qml` is a Quickshell singleton. It is the only source of visual values. UI
components must not contain color literals, radius literals used as decoration, or opacity literals.

## Public properties

| Property | Type | Source |
|---|---|---|
| `foreground` | color | `colors.toml` `foreground` |
| `background` | color | `colors.toml` `background` |
| `surface` | color | `colors.toml` `darker_background` → `dark_background` → `background` |
| `border` | color | `colors.toml` `selection` → `muted` |
| `muted` | color | `colors.toml` `muted` |
| `accent` | color | `colors.toml` `accent` |
| `urgent` | color | `colors.toml` `red` |
| `success` | color | `colors.toml` `green` |
| `warning` | color | `colors.toml` `yellow` |
| `startColor` | color | fixed semantic token `#2ea043` (green, ≥ 3:1 vs `surface`) |
| `stopColor` | color | fixed semantic token `#f85149` (red, ≥ 3:1 vs `surface`) |
| `radius` | int | `decoration:rounding` |
| `surfaceAlpha` | real | `decoration:active_opacity`; the single opacity/transparency value |
| `blurEnabled` | bool | `decoration:blur:enabled`; host blur feature flag |
| `blurRule` | string | `layerrule = blur, dockbar`; documented host prerequisite |
| `fontFamily` | string | Qt system font (`Qt.application.font`, monospace fallback) |
| `fontSizeCaption/Body/Title` | real | relative to Qt system font point size (`Qt.application.font.pointSize`) |
| `spacingXs/Sm/Md/Lg/Xl` | int | fixed 2/4/6/8/10 scale |
| `ready` | bool | true after first successful read (theme or fallback) |
| `fallbackActive` | bool | true when only `SystemPalette` values are available |
| `generation` | string | contents of `current/theme.generation` |

`startColor` and `stopColor` are the only permitted literals in the entire configuration.

**Contrast floor**: `Theme` computes the contrast ratio of text colors against `surface` (and
`background`); if below `4.5:1`, it blends the text color toward black or white until contrast reaches
at least `4.5:1`. `startColor` (`#2ea043`) and `stopColor` (`#f85149`) maintain at least `3:1`
contrast against `surface`, blended toward black or white when needed, while play-triangle and
stop-square shapes remain distinct from color.

**Opacity and transparency**: there is one value. `surfaceAlpha` is read from
`decoration:active_opacity` and applied directly as the card surface's alpha. There is no separate
transparency property, no blending of two values, and no clamp that changes the live value. If
`hyprctl` is unavailable on first run, `surfaceAlpha = 1.0` and `blurEnabled = false` until a live
read succeeds; that is a failure fallback, not a designed opacity.

**Blur**: `blurEnabled` reports the host's `decoration:blur:enabled` value. Actual blur on the card
also requires the user's Hyprland configuration to contain `layerrule = blur, dockbar`. The card
cannot create or detect that rule; `blurRule` documents it. The card does not substitute a different
alpha when blur is unavailable.

## Update contract

1. On start: read the active theme and query Hyprland once; then `ready = true`.
2. On `colors.toml` change, `theme.generation` change, or Hyprland `configreloaded`: re-read and
   update properties in place.
3. A bounded fallback re-read runs only while file watching is unavailable or unhealthy. It is
   documented, slow (30 s), and is not the primary update path.
4. No property change may require restarting the card; no reload may blank the UI.
5. While `ready` is false, components render with the previous values (or `SystemPalette` on first
   load). They never bind to `undefined`.

## Path resolution

```text
1. $XDG_STATE_HOME/omarchy/current/theme/colors.toml   (default ~/.local/state/...)
2. ~/.config/omarchy/current/theme/colors.toml         (legacy layout, if present)
3. SystemPalette fallback
```

The active path is resolved at read time so a theme switch that replaces the directory is picked up.

## Failure contract

| Condition | Behavior |
|---|---|
| `colors.toml` missing/unreadable | Use `SystemPalette`; `fallbackActive = true`; log once; keep rendering |
| A single color key malformed | Ignore that key, keep the rest |
| `hyprctl` unavailable/non-zero | Keep last known radius, surfaceAlpha, and blur state; first run uses radius 8, surfaceAlpha 1.0, blur false |
| Malformed `hyprctl` JSON | Keep previous value; log once |
| Layer rule absent | Card renders with the live `surfaceAlpha` but without blur; no error state |

## Forbidden

- Any hex/rgb literal outside `startColor`/`stopColor`.
- Reading Omarchy's generated app color files instead of the theme source.
- Treating transparency and opacity as separate values or deriving one from the other.
- Polling faster than the documented watch-failure fallback.
- Applying opacity/blur values that were not read from Hyprland/Omarchy, except the one-time
  unreadable-hyprctl fallback above.
- Claiming blur is active without the `layerrule = blur, dockbar` prerequisite.
- Depending on Omarchy host singletons (`Commons.Color`, `Commons.Style`) that are not present in a
  standalone `qs -p` run.

## Mock behavior

In fixture mode, Theme still reads the real theme; only Docker data is faked. If the developer wants
a specific palette, they switch the real Omarchy theme rather than editing Theme.
