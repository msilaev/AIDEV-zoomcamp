#!/usr/bin/env bash
# Start the EC2 instance, wait for it, fetch its new public IP,
# update the matching Host block in ~/.ssh/config, and SSH in.
set -euo pipefail

# --- config -----------------------------------------------------------------
# NOTE: instance i-0c78ae067ca432b08 was TERMINATED (2026-08-02). Launch a new
# instance (see ec2-claude-setup.md) and paste its new ID below before using.
PROFILE="ec2-dev"
REGION="eu-west-1"
INSTANCE_ID="i-0c78ae067ca432b08"
SSH_HOST="ec2-claude"                 # Host alias in ~/.ssh/config
SSH_USER="ubuntu"
IDENTITY="~/.ssh/claude-key.pem"
SSH_CONFIG="$HOME/.ssh/config"
NO_SSH="${1:-}"                       # pass --no-ssh to skip the final connect
# ---------------------------------------------------------------------------

echo ">> Starting instance $INSTANCE_ID ..."
aws ec2 start-instances --profile "$PROFILE" --region "$REGION" \
  --instance-ids "$INSTANCE_ID" >/dev/null

echo ">> Waiting for it to reach 'running' ..."
aws ec2 wait instance-running --profile "$PROFILE" --region "$REGION" \
  --instance-ids "$INSTANCE_ID"

IP=$(aws ec2 describe-instances --profile "$PROFILE" --region "$REGION" \
  --instance-ids "$INSTANCE_ID" \
  --query 'Reservations[].Instances[].PublicIpAddress' --output text)

if [[ -z "$IP" || "$IP" == "None" ]]; then
  echo "!! Could not get a public IP. Aborting." >&2
  exit 1
fi
echo ">> Public IP: $IP"

# --- update ~/.ssh/config ---------------------------------------------------
touch "$SSH_CONFIG"
if grep -qE "^[[:space:]]*Host[[:space:]]+$SSH_HOST([[:space:]]|$)" "$SSH_CONFIG"; then
  # rewrite the HostName line inside the matching Host block
  awk -v host="$SSH_HOST" -v ip="$IP" '
    $1=="Host" { inblock = 0; for (i=2;i<=NF;i++) if ($i==host) inblock=1 }
    inblock && $1=="HostName" { print "    HostName " ip; done=1; next }
    { print }
  ' "$SSH_CONFIG" > "$SSH_CONFIG.tmp" && mv "$SSH_CONFIG.tmp" "$SSH_CONFIG"
  echo ">> Updated HostName for '$SSH_HOST' in $SSH_CONFIG"
else
  # append a fresh Host block
  cat >> "$SSH_CONFIG" <<EOF

Host $SSH_HOST
    HostName $IP
    User $SSH_USER
    IdentityFile $IDENTITY
EOF
  echo ">> Added new Host block '$SSH_HOST' to $SSH_CONFIG"
fi

# drop any stale host key for this IP so SSH doesn't refuse the new instance
ssh-keygen -R "$IP" >/dev/null 2>&1 || true

# --- connect ----------------------------------------------------------------
if [[ "$NO_SSH" == "--no-ssh" ]]; then
  echo ">> Ready. Connect with:  ssh $SSH_HOST"
else
  echo ">> Connecting ..."
  exec ssh -o StrictHostKeyChecking=accept-new "$SSH_HOST"
fi
