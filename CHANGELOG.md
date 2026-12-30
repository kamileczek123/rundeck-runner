# Changelog

## 1.5.0

- `StrictHostKeyChecking=accept-new` in the runner-local ansible config: runner → target host
  keys are recorded on first use (TOFU) and verified afterwards; `known_hosts` persists in the
  stack volume.
- Pinned runner host key support on the inventory side: private key rendered from the secret
  store into the host-keys directory, public key into a per-runner `known_hosts` file consumed by
  the Rundeck server (`ssh-known-hosts-file`, `ssh-strict-host-key-checking`).

## 1.4.0

- `/usr/bin/python3` symlink in the image: playbooks that pin `ansible_python_interpreter`
  keep working for tasks delegated to localhost (the runner itself).

## 1.3.0

- Runner-local `ansible-runner.cfg` via `ANSIBLE_CONFIG` (inventory-repo configs are workstation
  oriented and break headless runs); the deploy framework repo is cloned inside the runner and
  wired through `roles_path`; `host` option passed to the playbook as `-e host=...`.

## 1.2.0

- Git credential helper also applied to `fetch` (a failed clone leaves `.git`, later runs skip
  the clone and died on an unauthenticated fetch).

## 1.1.0

- Deploy-time secret rendering: vault pass, git credentials and secret-store client credentials
  are rendered by the inventory stack deploy (secret store → host secrets dir → bind mount);
  the entrypoint is a clean sshd again.

## 1.0.0

- First image: python:3.12-slim + Ansible + community.docker + sshd (key-only), `deploy_stack`
  job (YAML + shell), CI build on `v*` tags.