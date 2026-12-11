#!/bin/sh
# Brings the server's swap to SWAP_GB (default 8) in total by adding one more swap file next to
# the existing one. The swap in use is never turned off: moving its pages back needs free memory,
# which a server that is already swapping does not have. Safe to run again; it adds nothing once
# the total is reached. Run as root.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/add_swap.sh
set -eu
TARGET_GB=${SWAP_GB:-8}
FILE=${SWAP_FILE:-/swapfile-extra}

main() {
echo "== Before"
swapon --show
free -m

have_mb=$(( $(awk '/^SwapTotal:/ { print $2 }' /proc/meminfo) / 1024 ))
add_mb=$(( TARGET_GB * 1024 - have_mb ))
if [ "$add_mb" -lt 64 ]; then
  echo "Swap is already ${have_mb} MB; nothing to add."
elif [ -e "$FILE" ]; then
  echo "$FILE already exists but swap is only ${have_mb} MB; check it by hand." >&2
  exit 1
else
  # Leave at least 5 GB of disk free for images, backups and logs.
  free_mb=$(df --output=avail -m / | tail -n 1 | tr -d ' ')
  if [ "$free_mb" -lt $(( add_mb + 5120 )) ]; then
    echo "Only ${free_mb} MB of disk free; not adding ${add_mb} MB of swap." >&2
    exit 1
  fi
  echo "\n== Adding ${add_mb} MB in $FILE"
  # Written out in full (not fallocate), so the file has no holes on any filesystem.
  nice -n 10 ionice -c 3 dd if=/dev/zero of="$FILE" bs=1M count="$add_mb" status=none
  chmod 600 "$FILE"
  mkswap "$FILE"
  swapon "$FILE"
  # Turned on again after a reboot.
  grep -qs "^$FILE " /etc/fstab || echo "$FILE none swap sw 0 0" >> /etc/fstab
fi

echo "\n== After"
swapon --show
free -m
echo "\n== Swap lines in /etc/fstab"
grep -E "\sswap\s" /etc/fstab || echo "(none: the first swap file will not come back after a reboot)"
echo "\n== Leftover report processes (should be none)"
pgrep -af "ruby -e require" | cut -c1-60 || echo "(none)"
}

main < /dev/null
