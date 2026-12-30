# PROJECT — rundeck-runner

## Problem

Running infrastructure deployments from a workstation couples every deploy to one laptop: it is
up when you deploy, it holds the credentials, and nothing else can trigger or extend the
automation. The runner moves the toolchain into a container on a server that Rundeck can reach;
Rundeck (or anything that can call the Rundeck API) triggers deploys; the runner stays stateless
between runs.

## Decisions

- The image carries ONLY the toolchain (Ansible, git, ssh, sshd). Inventory, secrets, host names
  and framework code live outside the image.
- One repo holds the whole runner project: build context, job definition, job script, resources
  snippet, docs. The inventory repo only pins the image tag and declares the stack.
- Secrets are rendered at stack deploy time from the secret store (deploy-time rendering), not
  baked into the image and not fetched by the entrypoint at container start. Rotation is a
  secret-store update plus a stack redeploy.
- The runner host key is pinned from the secret store so wipe + fresh deploy reproduces it;
  Rundeck verifies it through a per-runner `known_hosts` file.
- Runner → target host keys use TOFU (`accept-new`) with a persisted `known_hosts`.
- The job takes `host` and inventory path as OPTIONS (validated in the script), not from node
  attributes: one node per runner, many deployable targets.
- Notifications (e.g. n8n) are added later through the Rundeck API/webhook, never hardcoded.

## Roadmap

| Release | Scope |
| --- | --- |
| `1.0.0` | image + CI + job skeleton |
| `1.1.0`–`1.3.0` | deploy-time secret rendering, credential helper on fetch, runner-local ansible config + framework clone |
| `1.4.0` | `/usr/bin/python3` symlink for localhost-delegated tasks |
| `1.5.0` | TOFU for runner → targets; pinned host key + per-runner known_hosts (inventory repo side) |
| next | public GitHub release; additional layers (n8n, linux machines, terraform) |

## Glossary

- **runner** — the `rundeck-runner` container/service on a deploy host.
- **inventory repo** — the repo with `ini/`, `group_vars/`, `files/` and the playbook entrypoint
  that the runner clones and executes.
- **layer** — an automation domain executed through the runner (containers today; more later).
- **deploy_stack** — the Rundeck job that runs the inventory playbook for one stack.