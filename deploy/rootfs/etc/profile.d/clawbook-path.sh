# shellcheck shell=sh
# clawbook-lehre: puts ~/.local/bin into the search path, so programs the
# user installs into the home (e.g. "npm install -g --prefix ~/.local ...")
# are found at once - also when the folder did not exist when the shell or
# VS Code started. Debian's ~/.profile does the same, but only for login
# shells and only when the folder exists at login.
#
# Read by login shells (/etc/profile.d) and by bash through a line at the
# top of /etc/bash.bashrc (interactive shells such as VS Code terminals and
# tmux windows, and "ssh clawbook <cmd>"). POSIX sh; prints nothing.
if [ -n "${HOME:-}" ]; then
  case ":${PATH:-}:" in
    *":${HOME}/.local/bin:"*) ;;
    *) PATH="${HOME}/.local/bin${PATH:+:${PATH}}"; export PATH ;;
  esac
fi
