#!/bin/bash

# Husky (v9+) sources this before every Git hook, including commits made from
# GUI clients (VS Code, Android Studio) that do not start an interactive shell.

# Source NVM (Node.js, and Yarn installed into each Node version)
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && source "$NVM_DIR/nvm.sh" # This loads nvm
