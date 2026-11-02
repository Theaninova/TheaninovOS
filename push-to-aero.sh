#!/bin/sh
# One-time data push MONSTER -> aero (plan: docs/hybrid-server-plan.md §1).
# Append-only: nothing is deleted on either side, existing files on aero are
# never overwritten for ~/.ssh (identity), everything else updates in place.
set -eu

AERO="${AERO:-theaninova@192.168.0.48}"
P="$HOME/Projects"
D="$HOME/Documents"

# One shared ssh connection: the security-key PIN is asked once for the whole
# push (per ssh process), the rsyncs multiplex over the master.
CTL=$(mktemp -u /tmp/push-aero-ctl.XXXXXX)
SSHOPT="ssh -o ControlPath=$CTL"
trap 'ssh -o ControlPath="$CTL" -O exit "$AERO" 2>/dev/null || true; rm -f "$CTL"' EXIT

# bulk / old material staying on MONSTER (sshfs gives on-demand access later)
SKIP=" Strata Strata-data export proxima narwal typst esp32-arduino-lib-builder \
CCOS-legacy CCIO minimal-usb nixpkgs godot arduino-esp32 ghidra firmware_backup \
shadPS4 CCOS2 CCOS2a ccos-rs CCS ccs "

# abort before writing anything: aero reachable, ~160 G free for the push
# (no BatchMode: the id_ed25519_sk key needs a human touch to sign)
ssh -o ControlMaster=auto -o ControlPath="$CTL" -o ControlPersist=3600 \
  -o ConnectTimeout=5 "$AERO" true
avail=$(ssh -o ControlPath="$CTL" "$AERO" df -BG --output=avail /home | tail -1 | tr -dc 0-9)
[ "$avail" -ge 160 ] || { echo "aero has ${avail}G free, push needs 160G" >&2; exit 1; }

rsync -a --info=progress2 -e "$SSHOPT" "$P/wmmt-decomp/" "$AERO:$P/wmmt-decomp/"

for d in "$P"/*; do
  [ -d "$d" ] || continue   # stray files in ~/Projects (cdu.7z &co) are not transferred
  name=$(basename "$d")
  case "$SKIP" in
    *" $name "*) continue ;;
  esac
  [ "$name" = "wmmt-decomp" ] && continue
  rsync -a --info=progress2 -e "$SSHOPT" \
    --exclude .venv --exclude node_modules --exclude result \
    "$d/" "$AERO:$P/$name/"
done

rsync -a --info=progress2 -e "$SSHOPT" \
  --exclude PS4_Dump --exclude 2weistein \
  "$D/" "$AERO:$D/"

rsync -a --info=progress2 -e "$SSHOPT" \
  --exclude node_modules \
  "$HOME/.config/opencode/" "$AERO:.config/opencode/"
rsync -a --info=progress2 -e "$SSHOPT" "$HOME/.opencode-mem/" "$AERO:.opencode-mem/"
ssh -o ControlPath="$CTL" "$AERO" mkdir -p .local/share/opencode
rsync -a -e "$SSHOPT" "$HOME/.local/share/opencode/auth.json" "$AERO:.local/share/opencode/auth.json"
# --ignore-existing: aero keeps its own host identity and keys
rsync -a -e "$SSHOPT" --ignore-existing "$HOME/.ssh/" "$AERO:.ssh/"

echo "push complete: $(date)"
