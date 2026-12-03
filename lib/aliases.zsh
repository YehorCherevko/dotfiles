#
# Aliases
#

# Enable aliases to be sudo’ed
#   http://askubuntu.com/questions/22037/aliases-not-available-when-using-sudo
alias sudo='sudo '

_exists() {
  command -v $1 > /dev/null 2>&1
}

# Just bcoz clr shorter than clear
alias clr='clear'

# Go to the home directory (~) and clear the terminal window
alias q="~ && clear"

# Folders Shortcuts
[ -d ~/Downloads ]            && alias dl='cd ~/Downloads'
[ -d ~/Desktop ]              && alias dt='cd ~/Desktop'
[ -d ~/Projects ]             && alias pj='cd ~/Projects'
[ -d ~/Projects/Forks ]       && alias pjf='cd ~/Projects/Forks'
[ -d ~/Projects/Job ]         && alias pjj='cd ~/Projects/Job'
[ -d ~/Projects/Playground ]  && alias pjl='cd ~/Projects/Playground'
[ -d ~/Projects/Repos ]       && alias pjr='cd ~/Projects/Repos'

# Commands Shortcuts
alias e="$EDITOR"
alias -- +x='chmod +x'
alias x+='chmod +x'

# Open aliases (macOS has its own `open`; elsewhere OMZ's open_command,
# which uses xdg-open)
if [[ "$OSTYPE" != darwin* ]]; then
  alias open='open_command'
fi
alias o='open'
alias oo='open .'

# Run scripts
alias update="$DOTFILES/scripts/update.sh"
if [[ "$OSTYPE" == darwin* ]]; then
  alias bootstrap="$DOTFILES/scripts/setup-macos.sh"
else
  alias bootstrap="$DOTFILES/scripts/setup-ubuntu.sh"
fi

# Quick jump to dotfiles
alias dotfiles="cd $DOTFILES"

# Quick reload of zsh environment
alias reload="source $HOME/.zshrc"

# My IP (Ubuntu has `ip`, where `ifconfig` needs the net-tools package; macOS
# has only `ifconfig`)
if [[ "$OSTYPE" == darwin* ]]; then
  alias myip="ifconfig | awk '/inet / && \$2 != \"127.0.0.1\" {print \$2}'"
else
  alias myip="ip -4 -o addr show scope global | awk '{print \$4}' | cut -d/ -f1"
fi

# Show $PATH in readable view
alias path='echo -e ${PATH//:/\\n}'

# Download web page with all assets
alias getpage='wget --no-clobber --page-requisites --html-extension --convert-links --no-host-directories'

# Download file with original filename
alias get="curl -O -L"

# Yarn
alias ybw="yarn build:watch"
alias yba="yarn build:all"
alias ytw="yarn test:watch"
alias ytu="yarn test:unit":

alias git-root='cd $(git rev-parse --show-toplevel)'
alias cdgr='git-root'
