# tmux helpers, sourced from ~/.zshrc

# Start the tmux server through launchd (LaunchAgent com.anindo.tmux-server)
# when none is running, so it never becomes a child of VS Code. Quitting or
# crashing VS Code then leaves the sessions and their agents running.
_tmx_server() {
  # show-options needs a running server (even one with no sessions)
  tmux show -gv exit-empty >/dev/null 2>&1 && return 0
  launchctl kickstart "gui/$(id -u)/com.anindo.tmux-server" >/dev/null 2>&1 || return 0
  local i
  for i in {1..30}; do
    tmux show -gv exit-empty >/dev/null 2>&1 && break
    sleep 0.1
  done
  _tmx_wait_restore
}

# A fresh server restores the last tmux-resurrect save (tmux-continuum), and the
# restore ends by moving every attached client to the session that was active
# at save time. Wait until all saved panes exist (max ~10s), plus a short grace
# period for that final step, so tmx attaches only after the restore is done.
_tmx_wait_restore() {
  [[ $(tmux show -gv @continuum-restore 2>/dev/null) == on ]] || return 0
  local last
  for last in ~/.local/share/tmux/resurrect/last ~/.tmux/resurrect/last; do
    [[ -e $last ]] && break
  done
  [[ -e $last ]] || return 0
  local want=$(grep -c '^pane' "$last") i
  for i in {1..100}; do
    (( $(tmux list-panes -a 2>/dev/null | wc -l) >= want )) && break
    sleep 0.1
  done
  sleep 1
}

# tmx: sessions for this folder (<folder>, <folder>-2, ...).
# none: create <folder>. one: join it. several: join and show the list to pick from.
unalias tmx 2>/dev/null
tmx() {
  _tmx_server
  local base="$(basename "$PWD")"
  local -a mine
  mine=(${(f)"$(tmux ls -F '#S' 2>/dev/null | awk -v b="$base" '$0==b || index($0, b"-")==1 && substr($0, length(b)+2) ~ /^[0-9]+$/')"})
  local filter="#{||:#{==:#{session_name},$base},#{m:$base-*,#{session_name}}}"
  if (( ${#mine} == 0 )); then
    tmux new-session -s "$base" -c "$PWD"
  elif [[ -n $TMUX ]]; then
    if (( ${#mine} == 1 )); then tmux switch-client -t "=${mine[1]}"; else tmux choose-tree -s -f "$filter"; fi
  elif (( ${#mine} == 1 )); then
    tmux attach -t "=${mine[1]}"
  else
    tmux attach -t "=${mine[1]}" \; choose-tree -s -f "$filter"
  fi
}

# tmxn: always start a fresh session in this folder: <folder>-2, <folder>-3, ...
# Jump between all sessions from inside tmux with prefix s.
tmxn() {
  _tmx_server
  local base="$(basename "$PWD")" n=2
  while tmux has-session -t "=$base-$n" 2>/dev/null; do ((n++)); done
  tmux new-session -s "$base-$n" -c "$PWD"
}

# tmxa <name>: attach to a session (prefix of the name is enough if unique).
# Inside tmux it switches instead. No name: list sessions to pick from.
tmxa() {
  _tmx_server
  if [[ -z $1 ]]; then
    if [[ -n $TMUX ]]; then tmux choose-tree -s; else tmux a \; choose-tree -s; fi
  elif [[ -n $TMUX ]]; then
    tmux switch-client -t "$1"
  else
    tmux a -t "$1"
  fi
}

# Tab completion for tmxa: offers running session names with their window count
_tmxa() {
  local -a sessions
  sessions=(${(f)"$(tmux ls -F '#{session_name}:#{session_windows} windows#{?session_attached, (attached),}' 2>/dev/null)"})
  _describe 'tmux session' sessions
}
(( $+functions[compdef] )) && compdef _tmxa tmxa

# Outside tmux: short terminal title (folder name) instead of user@host:path,
# so VS Code tabs ("terminal.integrated.tabs.title": "${sequence}") stay readable.
if [[ -z $TMUX ]]; then
  ZSH_THEME_TERM_TITLE_IDLE="%1~"
  ZSH_THEME_TERM_TAB_TITLE_IDLE="%1~"
fi
