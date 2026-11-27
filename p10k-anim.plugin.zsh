# p10k-anim — an animated segment for Powerlevel10k.
# https://github.com/SoccerGee/p10k-anim
#
# Usage:
#   source /path/to/p10k-anim.plugin.zsh          # after powerlevel10k is loaded
#   add `anim` to POWERLEVEL9K_LEFT_PROMPT_ELEMENTS (or RIGHT)
#   p10k-anim <style>                             # switch styles live
#   p10k-anim list                                # show styles
#
# Configuration (set before sourcing, or change live then run `p10k-anim`):
#   P10K_ANIM_STYLE   style name (default: spinner)
#   P10K_ANIM_FPS     frames per second (default: per style)
#   P10K_ANIM_BG      background color (default: per style)
#   P10K_ANIM_FRAMES / P10K_ANIM_COLORS  set both to define a custom style
#
# How it works: a tiny zsh child ticks into a pipe; zle redraws the prompt on each
# tick. The segment text is expanded at draw time (p10k `-e`), so frames advance
# without rebuilding the prompt. The ticker is paused while a command runs and
# while the terminal/tmux pane is unfocused (CSI ?1004 focus reporting), so idle
# panes cost nothing and don't trip tmux activity monitoring.
# tmux users: `set -g focus-events on`.

typeset -ga P10K_ANIM_FRAMES P10K_ANIM_COLORS
typeset -g  P10K_ANIM_STYLE=${P10K_ANIM_STYLE:-spinner}
typeset -g  P10K_ANIM_BG
typeset -gi P10K_ANIM_FPS
typeset -gi _p10k_anim_i=0 _p10k_anim_pid=0 _p10k_anim_focused=1 _p10k_anim_fd=0
typeset -gA _p10k_anim_styles

# ── styles ───────────────────────────────────────────────────────────────────
# Each style function sets: frames colors bg fps (all same-width frames).

_p10k_anim_styles[spinner]='Braille spinner sweeping cyan → magenta'
function _p10k_anim_style_spinner() {
  frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
  colors=(51 45 39 33 63 99 135 171 207 201 171 135 99 63 33 39 45)
  bg=17; fps=4
}

_p10k_anim_styles[wave]='Rolling wave of block characters'
function _p10k_anim_style_wave() {
  local bars=('▁' '▂' '▃' '▄' '▅' '▆' '▇' '█' '▇' '▆' '▅' '▄' '▃' '▂')
  local -i n=${#bars} w=6 i j
  frames=()
  for (( i=0; i<n; i++ )); do
    local f=''
    for (( j=0; j<w; j++ )); do f+=${bars[(i+j*2)%n+1]}; done
    frames+=$f
  done
  colors=(39 38 44 43 49 48 84 83 49 44); bg=236; fps=8
}

_p10k_anim_styles[pulse]='A single dot breathing in and out'
function _p10k_anim_style_pulse() {
  frames=('·' '•' '●' '●' '•' '·' ' ' ' ')
  colors=(60 62 63 105 147 189 147 105 63 62); bg=234; fps=5
}

_p10k_anim_styles[bounce]='A ball bouncing side to side'
function _p10k_anim_style_bounce() {
  local -i w=5 i; frames=()
  for (( i=0; i<w; i++ ));   do frames+="${(l:i:: :)}●${(l:w-1-i:: :)}"; done
  for (( i=w-2; i>0; i-- )); do frames+="${(l:i:: :)}●${(l:w-1-i:: :)}"; done
  colors=(208 209 210 211 212 213 212 211 210 209); bg=52; fps=8
}

_p10k_anim_styles[rain]='Matrix-style falling glyphs'
function _p10k_anim_style_rain() {
  local g=('ﾊ' 'ﾐ' 'ﾋ' 'ｰ' 'ｳ' 'ｼ' 'ﾅ' 'ﾓ' 'ﾆ' 'ｻ' 'ﾜ' 'ﾂ' 'ｵ' 'ﾘ' 'ｱ' 'ﾎ' 'ﾃ' 'ﾏ' 'ｹ' 'ﾒ')
  local -i n=${#g} w=4 i j; frames=()
  for (( i=0; i<n; i++ )); do
    local f=''; for (( j=0; j<w; j++ )); do f+=${g[(i*7+j*3)%n+1]}; done; frames+=$f
  done
  colors=(22 28 34 40 46 40 34 28); bg=232; fps=6
}

_p10k_anim_styles[comet]='A comet with a fading tail'
function _p10k_anim_style_comet() {
  frames=('●     ' '○●    ' '∘○●   ' '·∘○●  ' ' ·∘○● ' '  ·∘○●' '   ·∘○' '    ·∘' '     ·' '      ')
  colors=(226 220 214 208 202 196 202 208 214 220); bg=234; fps=10
}

_p10k_anim_styles[dots]='Classic loading dots'
function _p10k_anim_style_dots() {
  frames=('   ' '.  ' '.. ' '...' ' ..' '  .')
  colors=(250); bg=238; fps=3
}

# ── engine ───────────────────────────────────────────────────────────────────
function p10k-anim() {
  local frames colors bg fps
  case $1 in
    list|-l) local k; for k in ${(ko)_p10k_anim_styles}; do
               printf '  %-8s %s\n' $k ${_p10k_anim_styles[$k]}; done; return ;;
    ''|custom) ;;
    *) (( ${+functions[_p10k_anim_style_$1]} )) || { print -u2 "p10k-anim: unknown style '$1'"; return 1 }
       P10K_ANIM_STYLE=$1 ;;
  esac
  if [[ $P10K_ANIM_STYLE != custom ]]; then
    _p10k_anim_style_$P10K_ANIM_STYLE
    P10K_ANIM_FRAMES=("${frames[@]}"); P10K_ANIM_COLORS=("${colors[@]}")
    (( ${+_p10k_anim_user_fps} )) || P10K_ANIM_FPS=$fps
    [[ -n $_p10k_anim_user_bg ]] || P10K_ANIM_BG=$bg
  fi
  _p10k_anim_restart_ticker
  zle && zle reset-prompt
  return 0
}

function prompt_anim() {
  p10k segment -b $P10K_ANIM_BG -e -t \
    '%F{${P10K_ANIM_COLORS[_p10k_anim_i % ${#P10K_ANIM_COLORS} + 1]}}${P10K_ANIM_FRAMES[_p10k_anim_i % ${#P10K_ANIM_FRAMES} + 1]}'
}

function _p10k_anim_start() {
  (( _p10k_anim_pid )) && return
  local fifo=${TMPDIR:-/tmp}/p10k-anim-$$
  mkfifo -m 600 $fifo || return
  ( zmodload zsh/zselect; local -i t=$(( 100 / (P10K_ANIM_FPS > 0 ? P10K_ANIM_FPS : 4) ))
    while zselect -t $t; print -n x; do :; done ) >$fifo 2>/dev/null &!
  _p10k_anim_pid=$!
  exec {_p10k_anim_fd}<>$fifo
  rm -f $fifo
  zle -F $_p10k_anim_fd _p10k_anim_tick
}
function _p10k_anim_restart_ticker() {
  _p10k_anim_stop
  (( _p10k_anim_fd )) && { zle -F $_p10k_anim_fd 2>/dev/null; exec {_p10k_anim_fd}>&-; _p10k_anim_fd=0 }
  _p10k_anim_pid=0
  _p10k_anim_start
  _p10k_anim_resume
}
function _p10k_anim_tick() {
  local junk; read -u $1 -k 1 junk
  while read -t 0 -u $1 -k 1 junk; do :; done   # drain backlog → one redraw
  (( _p10k_anim_i++ ))
  zle || return
  # reset-prompt erases the whole line (\e[J) and repaints it, RPROMPT last.
  # Wrap it in synchronized output (DEC 2026) so the terminal paints the frame
  # atomically; otherwise the right prompt visibly blinks every tick.
  # zle -R flushes the redraw inside the block. Unsupported terminals ignore it.
  print -n '\e[?2026h'
  zle reset-prompt
  zle -R
  print -n '\e[?2026l'
}
function _p10k_anim_pause()  { (( _p10k_anim_pid )) && kill -STOP $_p10k_anim_pid 2>/dev/null }
function _p10k_anim_resume() { (( _p10k_anim_pid && _p10k_anim_focused )) && kill -CONT $_p10k_anim_pid 2>/dev/null }
function _p10k_anim_stop()   { (( _p10k_anim_pid )) && kill -CONT -KILL $_p10k_anim_pid 2>/dev/null }

autoload -Uz add-zsh-hook add-zle-hook-widget
add-zsh-hook preexec _p10k_anim_pause
add-zsh-hook precmd  _p10k_anim_resume
add-zsh-hook zshexit _p10k_anim_stop

function _p10k_anim_focus_in()  { _p10k_anim_focused=1; _p10k_anim_resume }
function _p10k_anim_focus_out() { _p10k_anim_focused=0; _p10k_anim_pause }
zle -N _p10k_anim_focus_in; zle -N _p10k_anim_focus_out
bindkey '\e[I' _p10k_anim_focus_in
bindkey '\e[O' _p10k_anim_focus_out
function _p10k_anim_zle_init()   { print -n '\e[?1004h' }
function _p10k_anim_zle_finish() { print -n '\e[?1004l' }
add-zle-hook-widget zle-line-init   _p10k_anim_zle_init
add-zle-hook-widget zle-line-finish _p10k_anim_zle_finish

# Remember user overrides so style switches don't clobber them.
(( P10K_ANIM_FPS )) && typeset -g _p10k_anim_user_fps=1
[[ -n $P10K_ANIM_BG ]] && typeset -g _p10k_anim_user_bg=1
(( ${#P10K_ANIM_FRAMES} )) && P10K_ANIM_STYLE=custom

p10k-anim
