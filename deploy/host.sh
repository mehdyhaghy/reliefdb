# Server address and SSH key for the deploy scripts. They are kept out of git, in deploy/host.env
# (copy deploy/host.env.example). DEPLOY_HOST and DEPLOY_SSH_KEY in the environment win; a plain
# HOST is ignored, because shells such as zsh set it to this machine's own name.
HOST=; SSH_KEY=
env_file="$(git rev-parse --show-toplevel 2>/dev/null || pwd)/deploy/host.env"
[ -f "$env_file" ] && . "$env_file"
HOST=${DEPLOY_HOST:-$HOST}
SSH_KEY=${DEPLOY_SSH_KEY:-${SSH_KEY:-$HOME/.ssh/id_ed25519}}
: "${HOST:?Set HOST, e.g. root@your-server, in deploy/host.env}"
