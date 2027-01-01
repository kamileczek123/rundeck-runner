# New host instance — onboarding checklist

Everything below uses placeholders: `<host>` (target hostname, e.g. `web01`), `<domain>` (inventory
domain directory, e.g. `pa`), `<runner>` (runner stack name, convention: `rundeck-runner-<host>`),
`<registry>` (your container registry), `<secret-store-path>` (folder in your secret store).

## 1. Inventory repo

- Stack declaration for `<runner>` under `files/<domain>/<host>/<runner>/`:
  - `vars.yml`: `stack_dirs` (deploy dir, secrets dir 0700, host-keys dir, `.ssh` dir),
    `stack_templates` (the five rendered files listed in `docs/ARCHITECTURE.md`),
    secret-store declaration (project, environment, path `<secret-store-path>`),
  - `docker-compose.yml.j2`: the runner service (image `<registry>/rundeck-runner:<tag>`,
    mounts: deploy dir, secrets dir, host-keys dir, `known_hosts` file, read-only Rundeck ssh
    key material),
  - template files for the rendered secrets (byte-exact; no added newlines).
- Pin the image tag in the stacks list (`group_vars/<domain>/<host>/stacks.yml`).
- Deploy the stack with your usual ansible command.

## 2. Secret store

Folder `<secret-store-path>` with:

| secret key | content |
| --- | --- |
| `ansible_vault_pass` | vault password, byte-exact (verify size after render) |
| `git_credentials` | git credential store line for the inventory repo (any git host) |
| `infisical_client_id` / `infisical_client_secret` | secret-store client credentials |
| `runner_host_key_ed25519` | pinned runner host key, PRIVATE half (exact keygen file bytes) |
| `runner_host_key_ed25519_pub` | pinned runner host key, PUBLIC half (exact `.pub` file bytes) |

Generate the key pair OUTSIDE the wipe path (e.g. `/root/runner_hostkeys/` on the host) and keep
a backup copy; the secret store is the source of truth for re-deploys.

## 3. Post-deploy verification

```bash
ssh-keygen -lf <files>/<runner>/etc/ssh/hostkeys/ssh_host_ed25519_key   # fingerprint = pinned key
ssh-keygen -y -f <files>/<runner>/etc/ssh/hostkeys/ssh_host_ed25519_key # pub = known_hosts line
cat <files>/rundeck/home/rundeck/.ssh/known_hosts_runner_<runner>       # one line, right format
ls -lan <files>/<runner>/home/runner/secrets/                           # sizes + owner + 0600
```

## 4. Rundeck server

- Add the node to `resources.yml` (snippet: `resources/runner-node-snippet.md`), including
  `ssh-known-hosts-file` and `ssh-strict-host-key-checking`.
- SCM project importing `job/deploy_stack.yaml` from this repo.
- Target-host key: the Rundeck server's public key in the target host's `authorized_keys`
  (host-level; survives runner wipes).

## 5. First runs

1. `deploy_stack` with `dry_run=true` → review the plan.
2. `dry_run=false` → real deploy of one test stack.
3. Only then add more stacks/hosts to the denylist review and the inventory.