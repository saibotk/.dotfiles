# My Dotfiles

The collection of my precious dotfiles.

## Installation

To install run this command:

```
git clone https://github.com/saibotk/.dotfiles ~/.dotfiles; cd ~/.dotfiles; ./install.sh
```

This should install all dependencies and create symlinks to all needed files.

## Work Mac

On my work Mac the team's dotfiles set up the Mac (packages, settings, Homebrew paths via `~/.zprofile`).
This repo is cloned to `~/.dotfiles-personal` and its `install.sh` runs after theirs (also on every update),
so my `.zshrc`, git and ghostty config and nvim replace theirs. My Mac apps are in their `local/Brewfile`.

## Customization

It is possible to load your own commands you want to execute in the `.zshrc`. To add commands you want to execute on shell startup, just add a `localcommands` file with your commands in `~/.dotfiles/zsh/`.

## Thanks To...

@Jidbo for his dotfiles and nvim configurations.  
And the great macos realted configs and scripts from Dries Vints (@driesvints) which many parts are heavily copied from. See (https://github.com/driesvints/dotfiles).
Also thanks to @djfhe for his initial customizations of the macos dotfiles.
