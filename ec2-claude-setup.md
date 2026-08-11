# EC2 + Claude Code Setup Guide

Spin up an AWS EC2 instance, SSH into it, and run Claude Code inside tmux.

**Your setup (reference):**
- IAM user: `ec2-dev` (account `909251725488`)
- AWS CLI profile: `ec2-dev`
- Region: `eu-west-1`
- Key pair: `claude-key` → `~/.ssh/claude-key.pem`
- Instance: `i-0c78ae067ca432b08` (t2.medium), Public IP `3.253.12.19`

> Public IP changes every time you stop/start the instance. Re-run the
> `describe-instances` command below to get the current IP.

---

## 0. Prerequisites — check AWS CLI & identity

```bash
aws --version                              # CLI installed?
aws configure list --profile ec2-dev       # which keys/region are active
aws sts get-caller-identity --profile ec2-dev
```

The `Arn` must show `.../user/ec2-dev` (an IAM user), **not** `.../root`.

Set the region if missing:

```bash
aws configure set region eu-west-1 --profile ec2-dev
```

Optionally make the profile the session default (skip `--profile` each time):

```bash
export AWS_PROFILE=ec2-dev
```

**Troubleshooting `InvalidClientTokenId`** (invalid credentials):
```bash
env | grep -i aws                          # stale env vars override the file
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
cat -A ~/.aws/credentials                  # check for stray spaces/quotes
```
If keys are truly dead: IAM → Users → ec2-dev → Security credentials →
Create access key → `aws configure --profile ec2-dev`.

---

## 1. Create an SSH key pair (first time only)

```bash
mkdir -p ~/.ssh
aws ec2 create-key-pair --profile ec2-dev --key-name claude-key \
  --query 'KeyMaterial' --output text > ~/.ssh/claude-key.pem
chmod 400 ~/.ssh/claude-key.pem

# verify it's a real key, not an error message
head -1 ~/.ssh/claude-key.pem      # -> -----BEGIN RSA PRIVATE KEY-----
```

---

## 2. Ensure the region has a default VPC

```bash
aws ec2 create-default-vpc --profile ec2-dev --region eu-west-1
```
(If it already exists you'll get a harmless "already exists" error.)

---

## 3. Launch the instance

`AmazonEC2FullAccess` does **not** include `ssm:GetParameters`, so the
`resolve:ssm:` AMI shortcut fails. Look up the AMI ID with a plain EC2 call:

```bash
AMI=$(aws ec2 describe-images --profile ec2-dev \
  --owners 099720109477 \
  --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*" \
            "Name=state,Values=available" \
  --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
echo "Using AMI: $AMI"

aws ec2 run-instances --profile ec2-dev \
  --image-id "$AMI" \
  --instance-type t3.medium \
  --key-name claude-key \
  --block-device-mappings 'DeviceName=/dev/sda1,Ebs={VolumeSize=30,VolumeType=gp3}'
```

> Alternative: launch via the Console (EC2 → Launch instance). It handles the
> AMI lookup, VPC, and security group (tick **Allow SSH from My IP**)
> automatically. Log in as the **IAM user** `ec2-dev`, not root — use the
> account sign-in URL `https://909251725488.signin.aws.amazon.com/console`.

---

## 4. Find the instance (ID, state, IP)

```bash
aws ec2 describe-instances --profile ec2-dev \
  --query 'Reservations[].Instances[].{ID:InstanceId,State:State.Name,IP:PublicIpAddress,Type:InstanceType}' \
  --output table
```

If empty, check other regions (`--region eu-central-1`, etc.).

---

## 5. SSH into the instance

Ubuntu AMIs log in as the `ubuntu` user:

```bash
ssh -i ~/.ssh/claude-key.pem ubuntu@3.253.12.19
```

**If it hangs / times out** — open port 22 to your IP:
```bash
# find the security group
aws ec2 describe-instances --profile ec2-dev \
  --instance-ids i-0c78ae067ca432b08 \
  --query 'Reservations[].Instances[].SecurityGroups' --output table

# allow SSH from your current IP (swap in the sg-id)
MYIP=$(curl -s https://checkip.amazonaws.com)
aws ec2 authorize-security-group-ingress --profile ec2-dev \
  --group-id sg-xxxxxxxx --protocol tcp --port 22 --cidr ${MYIP}/32

# or allow a whole network range (e.g. a campus/office /16) so any IP
# in that block can connect — no need to re-run when your IP changes
aws ec2 authorize-security-group-ingress --profile ec2-dev \
  --group-id sg-0fa1f2493f93a5386 --protocol tcp --port 22 --cidr 130.233.0.0/16
```

> A `/16` range covers 65,536 addresses — convenient on a network where your IP
> shifts, but broader than a single `/32`. Fine for a campus/office block you
> trust; avoid `0.0.0.0/0` (the whole internet).

Other errors:
- `Unprotected private key file` → `chmod 400 ~/.ssh/claude-key.pem`
- `Permission denied (publickey)` → wrong key or used `root@` instead of `ubuntu@`

---

## 6. Install & run Claude Code (inside tmux)

On the instance:

```bash
# tmux keeps your session alive if SSH drops (first time: install it)
sudo apt update && sudo apt install -y tmux
tmux                          # start a tmux session

# install Claude Code
curl -fsSL https://claude.ai/install.sh | bash
source ~/.bashrc

claude                        # run it — authenticate via OAuth URL or API key

# run without permission prompts (autonomous) — fine on a disposable EC2 box
claude --dangerously-skip-permissions
```

**Auth options:**
- Subscription: `claude` prints an OAuth URL → open it in your local browser → paste code back
- API key: `export ANTHROPIC_API_KEY=sk-ant-...` (add to `~/.bashrc` to persist)

**Skip permission prompts:** `--dangerously-skip-permissions` (alias `--yolo`) lets
Claude run every tool without asking. Reasonable on a dedicated throwaway
instance; risky anywhere with data you care about. Make it the default on the box:
```bash
echo "alias claude='claude --dangerously-skip-permissions'" >> ~/.bashrc
source ~/.bashrc
```

### tmux cheat sheet

| Action | Keys / command |
|---|---|
| Start a session | `tmux` |
| Detach (leave it running) | `Ctrl+b`, release, then `d` |
| Reattach after reconnecting | `tmux attach` |
| List sessions | `tmux ls` |

`Ctrl+b` is the prefix: press and release it, *then* tap the next key.

Typical day:
```bash
ssh -i ~/.ssh/claude-key.pem ubuntu@<current-ip>
tmux attach          # or `tmux` if no session yet
# ... work with claude ...
# Ctrl+b then d       # detach, claude keeps running
exit                 # close SSH
```

---

## 7. Stop / start / terminate (manage cost)

| Command | Effect | Cost |
|---|---|---|
| **Stop** | Shut down, keep disk & data | Pay only for 30 GB disk (~$2.40/mo) |
| **Start** | Boot it back up (new public IP) | Resume hourly charge |
| **Terminate** | Delete instance + disk, permanent | $0 |

```bash
# stop when done for the day
aws ec2 stop-instances --instance-ids i-0c78ae067ca432b08 --profile ec2-dev

# start again later (then re-check the new public IP)
aws ec2 start-instances --instance-ids i-0c78ae067ca432b08 --profile ec2-dev

# delete permanently when finished with the module
aws ec2 terminate-instances --instance-ids i-0c78ae067ca432b08 --profile ec2-dev
```

> t3/t2.medium ≈ $0.04/hr (~$1/day if left running). **Stop it whenever you
> step away; terminate when you're done.**
