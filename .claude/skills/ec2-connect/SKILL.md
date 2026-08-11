---
name: ec2-connect
description: Manage the project's AWS EC2 instance. Start it (fetch new public IP, update ~/.ssh/config, SSH in) or stop it to save cost. Use when the user wants to start/connect to the EC2 box or stop it — e.g. "connect to ec2", "start the instance", "ssh to the server", "stop the instance", "shut down ec2".
---

# ec2-connect

Manage the project's EC2 instance:

- **Start & connect** (`connect.sh`) — power on, wait until running, read the
  freshly assigned public IP, rewrite the matching `Host` block in
  `C:\Users\mikes\.ssh\config`, and open an SSH session.
- **Stop** (`stop.sh`) — power off to save cost (keeps the disk & data).

## Config (edit in `connect.sh` if these change)

| Setting | Value |
|---|---|
| AWS profile | `ec2-dev` |
| Region | `eu-west-1` |
| Instance ID | `i-0c78ae067ca432b08` |
| SSH host alias | `ec2-claude` |
| Key file | `~/.ssh/claude-key.pem` |

## How to run

From Git Bash (the scripts use bash, awk, ssh-keygen — all present in MINGW64):

```bash
# start the instance, update ~/.ssh/config, and SSH in
bash .claude/skills/ec2-connect/connect.sh

# stop the instance when done (saves cost)
bash .claude/skills/ec2-connect/stop.sh
```

To prepare the connection but not open the SSH session (e.g. so VS Code
Remote-SSH can use the updated config), pass `--no-ssh`:

```bash
bash .claude/skills/ec2-connect/connect.sh --no-ssh
```

## What it does, step by step

1. `aws ec2 start-instances` — powers the instance on (no-op if already running).
2. `aws ec2 wait instance-running` — blocks until the state is `running`.
3. `aws ec2 describe-instances` — reads the new `PublicIpAddress`.
4. Rewrites the `HostName` line under `Host ec2-claude` in `~/.ssh/config`
   (appends a fresh Host block if the alias isn't there yet).
5. `ssh-keygen -R <ip>` — clears any stale host key so the new instance's
   fingerprint is accepted.
6. `ssh ec2-claude` — connects (unless `--no-ssh` was passed).

## Notes

- The instance's public IP changes on every stop/start — that's the whole
  reason this skill exists. After it runs, both `ssh ec2-claude` and VS Code
  Remote-SSH (`ec2-claude`) point at the current IP.
- Requires the security group to allow SSH (port 22) from your current network.
  See `ec2-claude-setup.md` if the connection times out.
- To stop the instance when done, run `stop.sh`. It waits for the `stopped`
  state and reminds you that only the EBS disk is billed until the next start.
