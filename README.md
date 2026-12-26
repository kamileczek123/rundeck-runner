# rundeck-runner

The deploy runner for `example/inventory`: a second service of the `rundeck` stack on target.example
that carries ONLY the Ansible toolchain the `deploy_stack` job needs. The `rundeck` service
itself stays on the stock `rundeck/rundeck` image.

## Layout

| Path | What |
| --- | --- |
| `build/` | image build context: `Dockerfile` (python:3.12-slim, ansible 12.1.0, community.docker 4.8.2, sshd key-only) + `entrypoint.sh` |
| `job/` | Rundeck `deploy_stack` job (YAML + shell) — content in the next step (`.rel01` scope 9) |
| `resources/` | fragment of the `containers-deploy` / `containers-ini` attributes for `resources.yml` |
| `.gitea/workflows/` | CI: build + push to `forge.example.com/example/rundeck-runner` on tag |

## Image

`forge.example.com/example/rundeck-runner:<tag>` — built by CI on `v*` tags; the containers
repo pins the tag in `files/xx/example/rundeck/vars.yml` (`image_name` / `release_version`).

## Relation to containers

The containers repo (`example/inventory`, `files/xx/example/rundeck/`) declares the runner as a
second compose service and mounts `/home/runner/deploy`, `/home/runner/deploy/secrets` (0700)
and the ssh host keys. The build context lives HERE, not in containers.

## Status

Skeleton (`.rel01`): build context + CI + docs. Job `deploy_stack` and the resources fragment
come next; see `/workspace/rel-specs/rundeck-runner/.rel01-task.md`.