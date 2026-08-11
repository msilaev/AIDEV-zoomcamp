#!/usr/bin/env bash
# Stop the EC2 instance to save cost (keeps the disk & data; new IP on restart).
set -euo pipefail

# --- config (keep in sync with connect.sh) ----------------------------------
# NOTE: instance i-0c78ae067ca432b08 was TERMINATED (2026-08-02). Update
# INSTANCE_ID here and in connect.sh after launching a new instance.
PROFILE="ec2-dev"
REGION="eu-west-1"
INSTANCE_ID="i-0c78ae067ca432b08"
# ---------------------------------------------------------------------------

echo ">> Stopping instance $INSTANCE_ID ..."
aws ec2 stop-instances --profile "$PROFILE" --region "$REGION" \
  --instance-ids "$INSTANCE_ID" >/dev/null

echo ">> Waiting for it to reach 'stopped' ..."
aws ec2 wait instance-stopped --profile "$PROFILE" --region "$REGION" \
  --instance-ids "$INSTANCE_ID"

echo ">> Stopped. You now pay only for the EBS disk until you start it again."
echo "   Restart with:  bash .claude/skills/ec2-connect/connect.sh"
