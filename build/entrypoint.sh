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

# --- secrets bootstrap from Infisical (container-internal, never on the host) ---
# The ONLY host-side secret is the bootstrap file (bind mount, dir 0700 / file 0600,
# owner 1000): /home/runner/secrets/infisical-bootstrap.yml
#   site_url: https://<infisical>
#   project_id: <uuid>
#   environment: <slug>
#   secret_path: /xx/example/rundeck-runner-example   (folder path; default "/")
#   client_id: <machine identity client id>
#   client_secret: <machine identity client secret>
# At start we login (universal auth), fetch three secrets and write them into the
# container layer (NOT the bind mount), chmod 600 runner:runner:
#   /home/runner/.vault_pass        (Infisical secret: ansible_vault_pass)
#   /home/runner/.gitea-credentials (Infisical secret: gitea_credentials)
#   /home/runner/.infisical-credentials.yml (Infisical secret: infisical_credentials_yml)
# Values are written verbatim (no added newline — vault_pass must stay byte-exact).
# Missing bootstrap => warn and continue (sshd still serves; deploy_stack fails with a
# clear message). Bootstrap present but fetch fails => die loudly.
BOOTSTRAP=/home/runner/secrets/infisical-bootstrap.yml
if [ -f "$BOOTSTRAP" ]; then
  python3 - "$BOOTSTRAP" <<'PY' || exit 1
import json, os, sys, urllib.request, yaml

boot = yaml.safe_load(open(sys.argv[1]))
site = boot["site_url"].rstrip("/")
proj = boot["project_id"]
env = boot["environment"]
spath = boot.get("secret_path", "/")

req = urllib.request.Request(
    site + "/api/v1/auth/universal-auth/login",
    data=json.dumps({"clientId": boot["client_id"],
                     "clientSecret": boot["client_secret"]}).encode(),
    headers={"Content-Type": "application/json"},
)
token = json.load(urllib.request.urlopen(req, timeout=30))["accessToken"]

def fetch(name):
    url = (f"{site}/api/v4/secrets/{name}?projectId={proj}"
           f"&environment={env}&secretPath={spath}")
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token})
    data = json.load(urllib.request.urlopen(req, timeout=30))
    sec = data.get("secret", data)
    if isinstance(sec, dict):
        sec = sec.get("value", "")
    return sec

targets = {
    "ansible_vault_pass": "/home/runner/.vault_pass",
    "gitea_credentials": "/home/runner/.gitea-credentials",
    "infisical_credentials_yml": "/home/runner/.infisical-credentials.yml",
}
for name, path in targets.items():
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(fetch(name))
    os.chown(path, 1000, 0)
print("entrypoint: secrets bootstrapped from Infisical")
PY
else
  echo "entrypoint: WARNING $BOOTSTRAP missing - secrets not bootstrapped; deploy_stack will fail" >&2
fi

exec /usr/sbin/sshd -D -e