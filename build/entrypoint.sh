#!/bin/sh
# entrypoint for rundeck-runner.
# Generates ssh host keys into the persisted volume on first start (so a rebuild does
# not change the host key), fixes the runner .ssh permissions for sshd StrictModes,
# then runs sshd in the foreground.
set -e

HOSTKEY_DIR=/etc/ssh/hostkeys
RUNNER_SSH=/home/runner/.ssh

mkdir -p "$HOSTKEY_DIR"
for type in rsa ed25519; do
  if [ ! -f "$HOSTKEY_DIR/ssh_host_${type}_key" ]; then
    ssh-keygen -q -t "$type" -f "$HOSTKEY_DIR/ssh_host_${type}_key" -N ''
  fi
done

# authorized_keys (Rundeck pub key) and id_rsa (outbound) are read-only mounts; the
# .ssh dir itself must be runner-owned and not group/world-writable (sshd StrictModes).
mkdir -p "$RUNNER_SSH"
chown runner:runner "$RUNNER_SSH"
chmod 700 "$RUNNER_SSH"

# ssh sessions do not inherit the PID 1 environment (compose `environment:`), so the
# job script sources RUNNER_* values from this file instead. Values are single-quoted
# (portable: dash has no printf %q).
env | grep '^RUNNER_' | while IFS='=' read -r k v; do
  esc=$(printf '%s' "$v" | sed "s/'/'\\\\''/g")
  printf "%s='%s'\n" "$k" "$esc"
done > /home/runner/runner.env
chown runner:runner /home/runner/runner.env
chmod 600 /home/runner/runner.env

exec /usr/sbin/sshd -D -e