# rundeck-runner

A deploy runner for Rundeck: a small container that carries ONLY the automation toolchain a
deploy job needs (Ansible + git + ssh today), so deployments are not coupled to a laptop.
Rundeck dispatches a job to the runner; the runner clones your inventory repo, validates the
request and runs the playbook against the target host.

The runner is deliberately dumb: one image, one job, one script. Everything domain-specific
(which framework, which hosts, which stacks) lives OUTSIDE the image — in the inventory repo
and in the Rundeck project configuration. That is what makes it extensible: add a "layer"
(another automation domain) by adding job steps, configs or a sibling job, not by rebuilding
the toolchain. See [docs/ADDING-LAYERS.md](docs/ADDING-LAYERS.md).

## Architecture in one picture

```
Rundeck server ──ssh──▶ runner container (this image)
                          │  job script: validate → clone inventory repo + framework repo
                          │                → ansible-playbook (roles from the framework)
                          │  secrets: rendered at stack deploy from your secret store (bind mount)
                          │  host key: pinned from your secret store (wipe-proof)
                          ▼
                        target host(s) over ssh (key auth, TOFU known_hosts)
```

The execution backend is two repos cloned inside the runner at run time:

- the **inventory repo** (your private repo: `main.yml` playbook, `ini/`, `group_vars/`, `files/`),
- the **framework repo** [`kamileczek123/container-stack-deployer`](https://github.com/kamileczek123/container-stack-deployer)
  (public: the `common`, `compose`, `docker`, `backup` roles the playbook's `include_role`
  resolves through `roles_path`). The framework ref is pinned per run with the job option
  `framework_ref` (default `main`); the URL can be overridden with `RUNNER_FRAMEWORK_URL` for
  forks or other frameworks (see [docs/ADDING-LAYERS.md](docs/ADDING-LAYERS.md)).

## Components

| Path | What |
| --- | --- |
| `build/` | image build context: `Dockerfile` (python:3.12-slim + Ansible + community.docker + sshd key-only) and `entrypoint.sh` (sshd in foreground; generates host keys only when missing) |
| `job/` | the Rundeck job: `deploy_stack.yaml` (job definition) + `deploy_stack.sh` (validation and execution) + `job/README.md` |
| `docs/` | architecture, new-host onboarding, adding layers |
| `resources/` | the `resources.yml` node snippet for your Rundeck server |
| `.gitea/workflows/` or `.github/workflows/` | CI: build and push the image on numeric tags (`X.Y.Z`) and on the `edge` branch; registry via variables/secrets |

## Parameterization

Nothing domain-specific is hardcoded. Configure through environment (set in the runner stack's
compose env) and job options:

| Env var | Meaning | Default |
| --- | --- | --- |
| `RUNNER_INVENTORY_URL` | git URL of the inventory repo (any forge: GitHub, Gitea, mirror) | required |
| `RUNNER_DENYLIST` | space-separated stack names the job must never deploy | empty |
| `RUNNER_FRAMEWORK_URL` | git URL of the framework repo (roles) | `https://github.com/kamileczek123/container-stack-deployer.git` |

Job options: `host`, `stacks_ini`, `stack`, `action` (deploy/undeploy), `ref` (default
`origin/HEAD`), `dry_run`, `framework_ref` (default `main`). The node filter in
`job/deploy_stack.yaml` is the regex `rundeck-runner-.*`; adjust it to your node naming.

**Tag convention:** numeric `X.Y.Z` everywhere — git tag = image tag = inventory pin, no `v`
prefix. CI builds release tags and the `edge` branch (stage builds).

## Image

`<registry>/rundeck-runner:<tag>` — built by CI on `v*` tags. Your inventory repo pins the tag
in the stack declaration (e.g. a `tag:` field in the stacks list). The image contains no
secrets, no inventory and no host names.

## Security model

- **No secrets in the image.** Credentials are rendered at stack deploy time from your secret
  store (Infisical today) into a host directory (0600, runner-owned) and bind-mounted into the
  container. Rotation = update the secret and re-run the stack deploy.
- **Pinned runner host key.** The runner's ssh host key (ed25519) is stored as a secret and
  rendered into the host-keys directory at deploy time, so a wipe + fresh deploy reproduces the
  same key. The public half is rendered into a per-runner `known_hosts` file that the Rundeck
  server consumes (`ssh-known-hosts-file` node attribute + `ssh-strict-host-key-checking`).
- **Runner → targets: TOFU.** `StrictHostKeyChecking=accept-new` in the runner's ansible ssh
  args: first connection to a new target records its host key in the persisted `known_hosts`;
  later connections verify it.
- **Key-only ssh, non-root runner.** sshd accepts public keys only; the runner process runs as
  an unprivileged user; the target connection uses a dedicated key stored in Rundeck Key Storage.
- **Denylist.** The job refuses to deploy the runner's own stack and other critical stacks
  (configured in the job script), so a job run can never take down the toolchain that runs it.

## Quick start (new host instance)

1. Declare the runner stack in your inventory repo (stack dirs, secrets templates, compose file).
2. Create the secret-store folder with the five secrets (vault pass, git credentials, secret-store
   client id/secret, runner host key private + public).
3. Deploy the stack; verify rendered secrets and the host-key fingerprint.
4. Add the node to your Rundeck `resources.yml` (snippet in `resources/`) and import the job
   through an SCM project.
5. Run the job with `dry_run=true`, then a full run.

Full checklist: [docs/NEW-HOST-INSTANCE.md](docs/NEW-HOST-INSTANCE.md).

## Extending

- Add an automation domain (linux machines, firewall configs, terraform, …): see
  [docs/ADDING-LAYERS.md](docs/ADDING-LAYERS.md).
- Add middleware or tooling inside the image: extend `build/Dockerfile` and cut a new tag.
- Internal design details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## License

MIT — see [LICENSE](LICENSE).