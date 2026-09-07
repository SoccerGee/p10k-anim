# p10k-anim

An animated prompt segment for [Powerlevel10k](https://github.com/romkatv/powerlevel10k).
Drop a living spinner, wave, comet, or Matrix rain into your zsh prompt. It only
animates while the prompt is idle **and** your terminal or tmux pane has focus,
so it costs nothing when you're not looking at it.

![all styles](assets/showcase.gif)

## Styles

| style     | what it looks like                          | preview |
|-----------|---------------------------------------------|---------|
| `spinner` | braille spinner sweeping cyan → magenta     | ![spinner](assets/spinner.gif) |
| `wave`    | rolling wave of block characters            | ![wave](assets/wave.gif) |
| `pulse`   | a single dot breathing in and out           | ![pulse](assets/pulse.gif) |
| `bounce`  | a ball bouncing side to side                | ![bounce](assets/bounce.gif) |
| `rain`    | Matrix-style falling glyphs                 | ![rain](assets/rain.gif) |
| `comet`   | a comet with a fading tail                  | ![comet](assets/comet.gif) |
| `dots`    | classic loading dots                        | ![dots](assets/dots.gif) |

Switch live from any prompt:

```zsh
p10k-anim wave
p10k-anim list
```

## Install

Requires zsh 5.3+ and Powerlevel10k. A Nerd Font is not required.

### Homebrew (macOS and Linux)

```zsh
brew install soccergee/tap/p10k-anim
```

Then in `~/.p10k.zsh`, add `anim` to your prompt elements and source the plugin
at the bottom of the file (it must load after Powerlevel10k):

```zsh
typeset -g POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(
  anim
  dir
  vcs
)

# ... at the end of ~/.p10k.zsh
P10K_ANIM_STYLE=spinner
source "$(brew --prefix)/share/p10k-anim/p10k-anim.plugin.zsh"
```

### git

```zsh
git clone https://github.com/SoccerGee/p10k-anim ~/.zsh/p10k-anim
```

and source `~/.zsh/p10k-anim/p10k-anim.plugin.zsh` instead. Oh My Zsh users can
clone into `$ZSH_CUSTOM/plugins/p10k-anim` and add `p10k-anim` to `plugins=(...)`,
but the prompt element still needs adding in `~/.p10k.zsh`.

Open a new shell.

### tmux

Add this so tmux forwards pane focus to the shell. Only the focused pane
animates, and inactive windows produce no output, so `monitor-activity`
stays quiet.

```
set -g focus-events on
```

## Configure

Set before sourcing, or change and run `p10k-anim` to apply:

```zsh
P10K_ANIM_STYLE=comet     # any style above
P10K_ANIM_FPS=6           # override the style's frame rate
P10K_ANIM_BG=234          # override the style's background (256-color code)
```

Roll your own by defining frames and colors. Every frame must be the same
width. Colors are cycled one per tick and need not match the frame count.

```zsh
P10K_ANIM_FRAMES=('|' '/' '-' '\\')
P10K_ANIM_COLORS=(196 202 208 214 220 226)
P10K_ANIM_BG=0
P10K_ANIM_FPS=8
source ~/.zsh/p10k-anim/p10k-anim.plugin.zsh
```

Preview 256-color codes in your terminal:

```zsh
for i in {16..255}; do print -Pn "%K{$i}%F{0} $i %k%f"; (( (i-15) % 12 == 0 )) && echo; done
```

## How it works

Powerlevel10k caches segment text when it builds the prompt, so a naive redraw
shows the same frame forever. p10k-anim registers its text with the `-e`
flag, which makes Powerlevel10k re-expand it on every redraw. A small zsh child
process sleeps with `zselect` (no forks) and writes one byte per tick into a
pipe. A `zle -F` handler wakes on that byte, drains any backlog, bumps the frame
counter, and calls `zle reset-prompt`.

The ticker is `SIGSTOP`ped in `preexec` and `SIGCONT`ed in `precmd`, so nothing
accumulates while a command runs. The line editor enables focus reporting
(`CSI ?1004 h`) and pauses the ticker on focus-out. The ticker is killed on
shell exit, and dies from `SIGPIPE` if the shell is force-killed.

## Known quirks

- Prompt lines in scrollback stay frozen on their last frame.
- Dragging a mouse selection across the live prompt line can be interrupted by a redraw.
- Redraws can repaint under Ctrl-R incremental search or a completion menu.
- Session recordings (asciinema, `script`) grow large because the prompt is redrawn several times a second.

## Regenerating the GIFs

The previews are rendered straight from the plugin's style definitions, so they
always match the code:

```zsh
python3 scripts/render-gifs.py          # all styles + showcase
python3 scripts/render-gifs.py comet    # one style
```

Requires Pillow and MesloLGS NF (glyphs it lacks fall back to system fonts).

## Releasing

```zsh
./scripts/release.sh 0.2.0
```

Tags, creates the GitHub release, and updates the formula in
[SoccerGee/homebrew-tap](https://github.com/SoccerGee/homebrew-tap) with the new
tarball's SHA256.

## License

MIT
