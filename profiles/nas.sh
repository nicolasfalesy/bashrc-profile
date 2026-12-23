#!/usr/bin/env bash
# profiles/nas.sh — TrueNAS SCALE.
#
# TrueNAS SCALE is Debian with a read-only root filesystem and apt disabled.
# Nothing in this file needs a system package: everything the profile uses on
# the NAS lives in the home folder (starship and ble.sh in ~/.local, fzf in ~/.fzf; see
# install.sh --profile nas). TrueNAS puts an apt-get stub on PATH that only says package
# tools are disabled, so lib/aliases.sh does define the package aliases (ni/nu/…);
# the unalias below removes them.

# The TrueNAS web Shell runs under middlewared, which has oom_score_adj -1000 ("never kill"), and every shell
# opened there inherits it. On 2026-10-27 a tmux started from that Shell made all its Claude sessions and their
# hooks unkillable: one runaway hook took 34.8 GB, and the kernel killed Minecraft, Chromium and sd-pam instead,
# which took down every session. SSH logins already get 0; put this shell back to 0 too. Raising the value needs
# no privilege, and builtins only, so no fork.
read -r _oom_adj < /proc/self/oom_score_adj 2>/dev/null && ((_oom_adj < 0)) && echo 0 2>/dev/null > /proc/self/oom_score_adj
unset _oom_adj

export ZPOOL="${ZPOOL:-tank}"          # override in ~/.bashrc.local
unalias apt ni np ns nu nclean 2>/dev/null   # no package manager on TrueNAS

# nvim unpacked by hand into ~/nvim-linux-x86_64 (no package manager on SCALE):
# put it on PATH and point it at its runtime files.
if [[ -d $HOME/nvim-linux-x86_64/bin ]]; then
    _path_prepend "$HOME/nvim-linux-x86_64/bin"
    export VIMRUNTIME="$HOME/nvim-linux-x86_64/share/nvim/runtime"
fi
command -v nvidia-smi >/dev/null 2>&1 && alias wn='watch -n 0.1 nvidia-smi'   # live GPU monitor

# ── ZFS shortcuts ────────────────────────────────────────────────────────────
alias zs='sudo zpool status -v'                                      # full status
alias zh='sudo zpool status -x'                                      # one-line health
alias zl='zfs list -o name,used,avail,refer,mountpoint'              # datasets
alias zsnap='zfs list -t snapshot -o name,used,creation -s creation' # snapshots
alias zio='zpool iostat -v 2'                                        # live I/O
alias smart='sudo smartctl -a'                                       # smart /dev/sda

# Extra lines for `sys`.
_sys_extra() {
    command -v zpool >/dev/null 2>&1 || return 0
    local line
    while read -r line; do
        [[ -n $line ]] && printf '\033[0;32mZFS:\033[0m      %s\n' "$line"
    done < <(zpool list -H -o name,size,alloc,free,cap,health 2>/dev/null | awk '{printf "%s %s used %s/%s (%s) %s\n",$1,$6,$3,$2,$5,$4}')
}

# dsv [-n] [pattern] — delete files that `zpool status -v` lists as damaged,
# then clear the pool errors. Default pattern: /mnt/$ZPOOL/
dsv() {
    local dry=0 pattern='' arg
    for arg in "$@"; do
        case $arg in
            -h|--help)
                cat <<'HELP'
Delete files reported as permanently damaged by `zpool status -v $ZPOOL`.

Usage: dsv [-n] [PATTERN]
  -n         dry run — list, don't delete
  PATTERN    only paths matching this (default: /mnt/$ZPOOL/)

Files are removed with sudo (they usually belong to other users/services).
After deleting, runs `zpool clear $ZPOOL`.
HELP
                return 0 ;;
            -n) dry=1 ;;
            -*) echo "dsv: unknown option '$arg'" >&2; return 1 ;;
            *)  [[ -z $pattern ]] || { echo "dsv: one pattern only" >&2; return 1; }; pattern=$arg ;;
        esac
    done
    pattern=${pattern:-/mnt/$ZPOOL/}
    command -v zpool >/dev/null 2>&1 || { echo "dsv: zpool not found" >&2; return 1; }

    local -a files=()
    mapfile -t files < <(sudo zpool status -v "$ZPOOL" 2>/dev/null | command grep -- "$pattern" | sed 's/^ *//')
    if (( ${#files[@]} == 0 )); then echo "dsv: no damaged files matching '$pattern'"; return 0; fi

    printf '%s file(s) matching %s:\n' "${#files[@]}" "$pattern"
    printf '  %s\n' "${files[@]}"
    (( dry )) && { echo "[dry run] nothing deleted"; return 0; }

    local confirm; read -rp "Permanently delete these ${#files[@]} file(s)? [y/N] " confirm
    [[ $confirm =~ ^[Yy]$ ]] || { echo "Aborted."; return 0; }

    local f removed=0 failed=0
    for f in "${files[@]}"; do
        if [[ -e $f ]] && sudo rm -v -- "$f"; then (( removed++ )); else echo "dsv: skipped $f" >&2; (( failed++ )); fi
    done
    printf '\nSummary: %d removed, %d failed/skipped\n' "$removed" "$failed"
    (( removed )) && sudo zpool clear "$ZPOOL" && echo "Pool errors cleared."
    return 0
}
_dsv_completions() {
    local cur=${COMP_WORDS[COMP_CWORD]}
    if [[ $cur == -* ]]; then COMPREPLY=($(compgen -W '-h --help -n' -- "$cur"))
    else COMPREPLY=($(compgen -d -- "${cur:-/mnt/$ZPOOL/}")); fi
}
complete -F _dsv_completions dsv

# pw — hand the vault master password to a helper session, without it ever touching
# the screen, the shell history or a command line. Prompts with no echo, writes the
# value to a root-only file that the helper reads once and shreds. A root timer shreds
# it after 10 minutes if nobody does; `pw -c` removes it yourself sooner.
pw() {
    local file=/root/.bw-master unit=bw-master-expire ttl=600 p
    case ${1-} in
        -h|--help) echo "pw       prompt for the vault master password -> $file (root-only, 0600, gone after $((ttl / 60)) min)"
                   echo "pw -c    remove that file without writing a new one"; return 0 ;;
        -c) sudo systemctl stop "$unit.timer" 2>/dev/null
            if sudo shred -u "$file" 2>/dev/null; then echo "pw: $file removed"; else echo "pw: nothing to remove"; fi; return 0 ;;
        '') ;;
        *) echo "pw: unknown option '$1'" >&2; return 1 ;;
    esac
    # read -rs: typed, not echoed. Type it rather than paste it — see cpy -p for why
    # pasting into `read` is unreliable in some terminals.
    read -rs -p 'master password: ' p || { echo; return 1; }
    echo
    [[ -n $p ]] || { echo "pw: empty, nothing written" >&2; return 1; }
    # stdin, not an argument: sudo logs its argv, and that log is shipped to Loki.
    if ! { printf '%s' "$p" | sudo tee "$file" >/dev/null && sudo chmod 600 "$file"; }; then unset p; return 1; fi
    unset p
    # A forgotten password must not wait for pw -c. A transient systemd timer runs outside
    # this shell, so it still fires if the ssh login drops; stopping the old one first means
    # a second pw gets its own full 10 minutes. The sh guard makes a run after the helper
    # already shredded the file a no-op instead of a failed unit, and --collect unloads it.
    sudo systemctl stop "$unit.timer" 2>/dev/null
    if ! sudo systemd-run --quiet --collect --unit="$unit" --on-active="$ttl" --timer-property=AccuracySec=1s \
            /bin/sh -c '[ ! -e "$1" ] || exec shred -u "$1"' sh "$file"; then
        sudo shred -u "$file"; echo "pw: could not set its expiry, so it was removed" >&2; return 1
    fi
    echo "pw: written to $file ($(sudo stat -c '%a %U' "$file")) for $((ttl / 60)) minutes — tell the helper it is there"
}

# ── A pile of Claude sessions ────────────────────────────────────────────────
# tmake <N> — start tmux sessions claude1..claudeN, each running Claude Code in ~.
# Added 2026-09-29 (his ask: "cmd 8 makes 8 tmux sessions with claude inside"); he
# renamed it tmake the same day, since "cmd" said nothing about what it does.
# His picks: names claude1..claudeN; ones already running are left alone and
# only the missing ones are made; it stays where you are (no attach). NAS only.
# Claude runs as the pane's command (not typed in with send-keys), so it starts
# the same way every time; when it quits, the pane drops to a shell instead of
# closing. BASHRC_TMAKE_RUN replaces the claude command (the smoke test uses it).
tmake() {
    command -v tmux >/dev/null 2>&1 || { echo "tmake: tmux is not installed (run prereqs)" >&2; return 1; }
    case ${1-} in
        -h|--help|'')
            cat <<'HELP'
tmake - start tmux sessions with Claude Code running in each one.

Usage: tmake <N>     make claude1..claudeN (1 to 16), each running claude in ~

Sessions that already exist are left alone; only the missing ones are made.
You stay where you are. Get to one with: t claude3
Kill all but some later with: tkill claude1 claude2 (keeps those two)
HELP
            return 0 ;;
    esac
    # Capped at 16: a typo like "tmake 80" would start 80 Claudes, and each one
    # holds a few hundred MB of RAM on a box that is already short of it.
    if ! [[ $1 =~ ^[0-9]+$ ]] || (( 10#$1 < 1 || 10#$1 > 16 )); then
        echo "tmake: give a number from 1 to 16 (tmake -h for help)" >&2; return 1
    fi
    local n=$((10#$1)) i s run
    local -a made=() had=()
    if [[ -n ${BASHRC_TMAKE_RUN-} ]]; then run=$BASHRC_TMAKE_RUN
    else
        local bin; bin=$(type -P claude) || { echo "tmake: claude is not on PATH" >&2; return 1; }
        # Same flag as the claude alias in lib/aliases.sh; an alias does not reach a pane command.
        run="$(printf %q "$bin") --dangerously-skip-permissions"
    fi
    # BROWSER: the pane command skips bashrc, so pass on what this shell has
    # (open-on-laptop over ssh), or claude's login links would go nowhere.
    local -a env=()
    [[ -n ${BROWSER-} ]] && env=(-e "BROWSER=$BROWSER")
    for (( i = 1; i <= n; i++ )); do
        s=claude$i
        if tmux has-session -t "=$s" 2>/dev/null; then had+=("$s"); continue; fi
        if tmux new-session -d -s "$s" -c "$HOME" "${env[@]}" "$run; exec bash -l"; then made+=("$s")
        else echo "tmake: could not make $s" >&2; fi
    done
    (( ${#made[@]} )) && echo "Made ${#made[@]}: ${made[*]}"
    (( ${#had[@]} )) && echo "Already running, left alone: ${had[*]}"
    echo "Jump in with: t claude1"
}

# ── Open links on the laptop ─────────────────────────────────────────────────
# Over ssh (or in tmux, whose panes may have outlived the ssh login that
# started them), programs that want a browser hand the link to bin/open-on-laptop,
# which asks the laptop to open it in Brave. Local console keeps whatever BROWSER
# it had. Added 2026-09-28; the laptop half is nic-ssh-links, its ssh wrapper
# (a kitty watcher until 2026-10-27).
if [[ -n ${SSH_CONNECTION-}${TMUX-} ]] && [[ -x $HOME/.local/bin/open-on-laptop ]]; then
    export BROWSER=open-on-laptop
fi
