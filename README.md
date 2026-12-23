# bashrc-profile

[![smoke](https://github.com/nicolasfalesy/bashrc-profile/actions/workflows/smoke.yml/badge.svg)](https://github.com/nicolasfalesy/bashrc-profile/actions/workflows/smoke.yml)

A modular bash configuration for every machine I touch — a Raspberry Pi 4 (Docker host),
a TrueNAS SCALE box, a laptop running Omarchy (Arch + Hyprland), and the odd Debian server — with one installer that
knows which machine it is on and what that machine needs.

```bash
curl -fsSL https://raw.githubusercontent.com/nicolasfalesy/bashrc-profile/main/install.sh | bash
```

Or from a clone: `bash install.sh` (add `--dry-run` to preview, `--help` for options).

## What you get

| Area | Highlights |
|------|-----------|
| Prompt | [starship](https://starship.rs) "Aurora" theme ("Waterloo Gold" on the UW servers, "Omarchy Auto" — which retints itself to match the desktop theme — on the laptop), [fzf](https://github.com/junegunn/fzf) Ctrl-R / Ctrl-T / Alt-C, [ble.sh](https://github.com/akinomyoga/ble.sh) highlighting + autosuggestions, optional [zoxide](https://github.com/ajeetdsouza/zoxide) `z`/`zi` (`--with-zoxide`) |
| Speed | ~10 ms inside `bashrc` on the NAS, ~31 ms on a Pi 4, 7 ms on the Omarchy laptop: cached `starship`/`zoxide` init, bash-completion loaded on first Tab, big modules lazy-loaded. ble.sh, when enabled, adds a lot more on top of that (about 0.2 s on the NAS and 0.9 s on the Pi 4, 2026-12-23) — measure with `BASHRC_TIMING=1` before assuming it is cheap |
| Navigation | `cd` auto-lists, `ll`, `up 3`, `mkcd`, `take <url>`, `tre` |
| Files | `extract`, `ftext`, `size`, `bak`/`bak -r`, `diff2`, `path` |
| Clipboard | `cpy` / `pst` on every machine — `cat notes.txt \| cpy` puts it on your laptop's clipboard straight out of an SSH session (OSC 52), and `cpy -p` catches a paste coming the other way |
| System | `sys`, `psg`, `port`, `killport`, `topp`, `myip`, `weather`, `t` (tmux), `tkill` (kill every tmux session except the ones you name) |
| Services | git (`gs`, `gcm`, `glog`…), systemd (`scs`, `screstart`, `sclog`…), Docker Compose (`dcu`, `dcd`, `dcr`, `dcl`, `dps`) |
| Dev (C, C++, Rust, Python, make) | `ru` / `run` / `rud` / `rund` (valgrind) / `rut` (test suite) / `mkt` / `mkmake` — lazy-loaded |
| Per machine | **pi**: `temp`, `wt`, `cloud` (Cloudflare tunnel) · **nas**: ZFS shortcuts, `dsv`, `wn`, `tmake` (a pile of Claude sessions in tmux) · **desktop**: `vpn`, `note`, Alacritty/GRUB helpers · **omarchy**: layered on top of Omarchy's own bash setup, prompt follows the desktop theme and shows your next class, themed lazygit, fastfetch card on a new terminal · **uw**: no-root student servers, Waterloo Gold prompt |
| Timing | `BASHRC_TIMING=1 bash -i` prints startup ms. ble.sh's first prompt redraw wipes that line, so the same number is always written to `~/.cache/bashrc-profile/last-startup-ms` |
| Housekeeping | `bt` (edit a module — syntax-checked and reloaded on save), `bgit` (git in the repo from anywhere), `bup` (pull + relink + reload), `prereqs` (install dependencies), `reload`, `tests/smoke.sh` |

Full reference: [docs/FEATURES.md](docs/FEATURES.md).

## Layout

```
bashrc                 entry point (~/.bashrc → this)
lib/core.sh            options, history, PATH, env, readline, completion
lib/aliases.sh         aliases + bt / bup / prereqs
lib/navigation.sh      ll, cd, up, mkcd, take, tre
lib/files.sh           extract, ftext, size, bak, diff2, path
lib/clipboard.sh       cpy, pst (OSC 52 — works over SSH)
lib/system.sh          sys, psg, port, killport, topp, myip, weather, t, tkill, rcon
lib/dev.sh             dev commands for C, C++, Rust, Python, make (lazy-loaded)
lib/prompt.sh          fzf, starship, ble.sh, optional zoxide (always last)
profiles/{pi,nas,desktop,omarchy,uw,server}.sh
themes/aurora.toml     starship theme, linked as ~/.config/starship.toml
themes/waterloo-gold.toml   linked instead on the uw profile (bt theme edits whichever is linked)
themes/omarchy-auto.toml    starship theme for the omarchy profile — colours by name only,
                       rendered against the desktop theme (bt theme edits this one)
bin/starship-omarchy-palette   renders it from the current Omarchy theme's colors.toml
hooks/50-starship-palette      theme-set hook that re-runs the renderer
bin/claude-account     switch between saved Claude logins (laptop only since 2026-11-21)
bin/open-on-laptop     open a link from an SSH session in the laptop's browser
blerc                  ble.sh settings, linked as ~/.blerc
legacy/                the old single-file uw_bashrc and TrueNAS zshrc (reference only)
bashrc.local.example   template for ~/.bashrc.local (secrets, ssh hosts — never committed)
install.sh             install / --update / --deps-only / --uninstall
tests/smoke.sh         parse + shellcheck + start every profile in a sandbox and call the functions;
                       also runs tests/claude-account.sh and tests/dev.sh
.githooks/pre-push     the same checks as CI before every push (git config core.hooksPath .githooks)
.github/workflows/     CI: runs tests/smoke.sh and an installer dry run on every push and PR to main
.shellcheckrc          repo-wide shellcheck settings (the code is shellcheck-clean)
docs/                  ARCHITECTURE, FEATURES, SETUP, AUDIT
```

How it fits together: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
Per-machine install notes (Pi, TrueNAS, laptop): [docs/SETUP.md](docs/SETUP.md).

## Machine profiles

The installer detects the profile (`/proc/device-tree/model` → **pi**, TrueNAS
middleware → **nas**, `/usr/share/omarchy` → **omarchy**, a display → **desktop**, a `uwaterloo.ca` hostname or DNS
search domain → **uw**, else **server**) and writes it to
`~/.config/bashrc-profile/config`. Override with `install.sh --profile nas` or
edit later with `bt config`.

| | pi | nas | desktop | omarchy | uw | server |
|---|---|---|---|---|---|---|
| System packages | apt/nala | ✗ (read-only root) | apt/nala | pacman (only what Omarchy lacks) | ✗ (no root) | apt/nala |
| starship / fzf | apt, fallback `~/.local/bin` (fzf: `~/.fzf`) | `~/.local/bin` only (fzf: `~/.fzf`) | apt, fallback `~/.local/bin` (fzf: `~/.fzf`) | Omarchy's own | `~/.local/bin` only (fzf: `~/.fzf`) | apt, fallback (fzf: `~/.fzf`) |
| ble.sh (syntax highlighting) | on | on (`~/.local/share/blesh`) | on | on by default (costs ~205 ms per shell; `--no-blesh` skips it, and the laptop has had it off since 2026-10-27) | on | on |
| fastfetch on new terminal | off | off | on | on, from `profiles/omarchy.sh` (first shell in a new window only; keep `BASHRC_FASTFETCH=0` or it draws twice) | off | off |
| starship theme | Aurora | Aurora | Aurora | Omarchy Auto | Waterloo Gold | Aurora |
| Extras | raspi-utils, nala, wireguard | GPU `wn`, hand-unpacked nvim | alacritty, clipboard, Nerd Font, wireguard | next class in the prompt, themed lazygit, wireguard | `rm -iv`, `~/bin` | — |

The **omarchy** profile is layered, not a takeover: `~/.bashrc` keeps loading
Omarchy's own rc and then sources this repo from a marked block, so deleting that
block reverts everything. Where both define the same name, `profiles/omarchy.sh`
decides who wins and moves the loser to a new name (details in
[docs/FEATURES.md](docs/FEATURES.md#profile-omarchy-profilesomarchysh)).

zoxide (`z`, `zi`) is off everywhere unless you install with `--with-zoxide` or set
`BASHRC_ZOXIDE=1` in `bt config`.

## Daily use

```bash
bt            # edit lib/aliases.sh        bt pi / bt system / bt local / bt config / bt readme
              # on save: bash -n, then the profile is reloaded in this shell
bgit status   # git inside the repo from anywhere: bgit add -A && bgit commit -m … && bgit push
reload        # re-source ~/.bashrc
bup           # install.sh --update: show incoming commits and ask, git pull, relink, add new toggles, reload
prereqs       # (re)install this profile's dependencies    prereqs --with-dev
prereqs --upgrade   # refresh ble.sh nightly / starship / fzf / zoxide to their latest
bash "$BASHRC_PROFILE_DIR/tests/smoke.sh"   # before committing: every profile still loads and works
BASHRC_TIMING=1 bash -i                     # how long does startup take?
BASHRC_PROFILE=pi BASHRC_BLESH=0 bash -i    # try another profile / toggle without editing anything
```

Secrets and host-specific aliases (ssh shortcuts, RCON password, Cloudflare tunnel
name, pool name) live in `~/.bashrc.local`, seeded from `bashrc.local.example`.

## Uninstall

```bash
bash ~/.local/share/bashrc-profile/install.sh --uninstall
```
Removes the symlinks and restores the newest `~/.bashrc.bak.*`. Packages stay.

MIT — see [LICENSE](LICENSE).
