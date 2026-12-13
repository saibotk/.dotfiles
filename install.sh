#!/bin/sh

# Path to this repo, wherever it is cloned (e.g. ~/.dotfiles-personal on my work Mac)
DOTFILES=$(cd "$(dirname "$0")" && pwd)
export DOTFILES

echo "Setting up your system..."
echo "Your dotfiles path: $DOTFILES"

if [ ! -d $HOME/.znap/znap ]; then 
  echo "Installing znap..."
  sh -c "$(git clone --depth 1 -- https://github.com/marlonrichert/zsh-snap.git $HOME/.znap/znap)"
fi

# Removes .zshrc from $HOME (if it exists) and symlinks the .zshrc file from the .dotfiles
rm -rf $HOME/.zshrc
ln -s $DOTFILES/zsh/.zshrc $HOME/.zshrc

# Install package manager release age policies (a bash script, run on its own so its strict mode
# and a failure stay out of this script)
bash "$DOTFILES/install-policies.sh" || echo "Could not install all release age policies (see above)."

# Relink other software configs

# git
# We only include our config here to allow other tools to still modify the gitconfig locally with user specific paths etc.
# E.g. znap adds maintenance entries there.
if ! grep -q "path = $DOTFILES/.gitconfig" ~/.gitconfig; then
echo "Adding gitconfig include statement to ~/.gitconfig"

echo """
[include]
path = $DOTFILES/.gitconfig
""" >> $HOME/.gitconfig
fi

# nvim
rm -rf $HOME/.config/nvim
mkdir -p $HOME/.config
ln -s $DOTFILES/nvim $HOME/.config/nvim

# ghostty
rm -rf $HOME/.config/ghostty
mkdir -p $HOME/.config
ln -s $DOTFILES/ghostty $HOME/.config/ghostty

# Install NVIM plugins:
if command -v nvim >/dev/null 2>&1; then
  nvim --headless "+Lazy! restore" +qa
fi

echo "Done! All set up, ready to be used!"
