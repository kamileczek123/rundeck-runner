# Architecture

## Image

- Base `python:3.12-slim`; installs `git`, `openssh-client`, `openssh-server`, `ca-certificates`,
  Ansible and the `community.docker` collection (pinned versions in the Dockerfile).
- `/usr/bin/python3` is a symlink to `/usr/local/bin/python3`: playbooks that pin
  `ansible_python_interpreter=/usr/bin/python3` also work for tasks delegated to localhost.
- `entrypoint.sh` runs sshd in the foreground. It generates ssh host keys ONLY when missing
  (rsa + ed25519), so a pinned key rendered into the host-keys directory survives restarts and
  wipe + fresh deploy.
- The runner process runs as an unprivileged user; sshd is key-only (no passwords).

## Stack declaration (inventory repo side)

The runner is deployed as an ordinary stack of the inventory repo:

- `stack_dirs` — host directories: deploy clone dir, secrets dir (0700), host-keys dir, `.ssh` dir.
- `stack_templates` — files rendered at deploy time from secret-store secrets:
  - `vault_pass` — ansible-vault password, byte-exact (no added newline),
  - git credential store line for the inventory repo,
  - secret-store client credentials (id + secret) for playbook-time secret lookups,
  - pinned runner host key (private) into the host-keys dir (0600, root-owned),
  - pinned runner host key (public) into a per-runner `known_hosts` file for the Rundeck server.
- `infisical_secrets` (or the equivalent of your secret store) — project, environment and path
  from which the secrets above are fetched at deploy time.

Bind mounts give the container: the deploy dir, the secrets dir (as `/home/runner/secrets`),
the host-keys dir (as `/etc/ssh/hostkeys`), a `known_hosts` file, and read-only the Rundeck
server's ssh key material used for the runner → target connections.

## Job flow (`deploy_stack.sh`)

1. Required options present (`host`, inventory path, `stack`).
2. Stack not in the denylist (runner's own stack and other critical stacks).
3. `action` ∈ {deploy, undeploy}; `dry_run` ∈ {true, false}.
4. flock — one execution at a time.
5. Inventory repo: clone if missing, otherwise fetch — both with the git credential helper
   pointing at the rendered credentials file. `ref` must be an ancestor of `origin/master`.
6. Framework repo (`kamileczek123/container-stack-deployer` by default, overridable with
   `RUNNER_FRAMEWORK_URL`): cloned at the pinned ref (job option `framework_ref`, default
   `main`) or checked out at it; wired into the runner-local ansible config through
   `roles_path`. The inventory playbook resolves `include_role: docker/compose` through it.
7. A runner-local ansible config is generated (`ANSIBLE_CONFIG`): `roles_path` on the framework,
   `remote_user`, pipelining, ssh args with `StrictHostKeyChecking=accept-new`, `become = False`.
8. `ansible-playbook` with overrides: target host, stack list, no stack-file fetch, no become,
   secret-store credentials file, `--vault-password-file`, `--check --diff` when `dry_run=true`.

Options are passed as separate argv entries; the script never builds a shell string from them.

## Trust model

- **Rundeck server → runner:** the runner's ed25519 host key is pinned from the secret store;
  the public half is rendered into `/…/.ssh/known_hosts_runner_<name>`; the Rundeck node carries
  `ssh-known-hosts-file` pointing at it and `ssh-strict-host-key-checking: 'true'`. The Rundeck
  server's sshj executor verifies the runner against that file only.
- **Runner → targets:** TOFU. First connection records the target host key in the persisted
  `known_hosts`; later connections verify. Acceptable on private networks; pin explicitly if you
  need stronger guarantees.
- **Rundeck server → runner auth:** a dedicated key pair in Rundeck Key Storage; the public half
  lives in the target host's `authorized_keys` (host-level, survives runner wipes).

## Failure modes worth knowing

- A secret rendered with an extra trailing newline (paste artifact) breaks byte-exact consumers
  (vault pass). Verify sizes after deploy, not before.
- A rendered file owned by the wrong uid breaks the runner user (0600 + wrong owner = unreadable).
- An inventory-repo ansible config meant for a workstation (vault path, become prompts) breaks
  headless runs — hence the runner-local config via `ANSIBLE_CONFIG`.
- A failed clone leaves `.git` behind: later runs skip the clone and must still authenticate the
  fetch.