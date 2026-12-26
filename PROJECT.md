# PROJECT — rundeck-runner

## Problem

Deploying `example/inventory` stacks requires an Ansible toolchain on a host that Rundeck can
reach. Doing it from the owner's Mac couples deploys to a laptop. The runner moves the toolchain
into a container on target.example; Rundeck runs the `deploy_stack` job there; n8n will call the job
through the Rundeck API later.

## Decisions

- Image name `rundeck-runner` (not `deploy-runner`) — owner correction 2026-12-27.
- This repo holds the WHOLE runner project: build context + job + resources fragment.
- Remote for now: Gitea `example/rundeck-runner`; later GitHub `kamileczek123/rundeck-runner`
  with a release as the source of truth.
- Build context lives here with a CI pipeline pushing to `forge.example.com/example/rundeck-runner`;
  the containers repo only pins the image tag.
- `wud.link.template` in containers points at this repo's releases.
- Out of scope: n8n, WUD, LLM, editing `stacks.yml`, WUD/links cleanup.

## Roadmap

| Release | Scope |
| --- | --- |
| `.rel01` | repo skeleton: build context (renamed), CI, docs; containers activation diff |
| next | job `deploy_stack` (YAML + shell), resources fragment, Q2 mapping (prod1/ampf) |
| `1.0.0` | first image tag + containers deploy of the runner service |

## Glossary

- **runner** — the `rundeck-runner` container/service on target.example.
- **deploy_stack** — the Rundeck job that runs `ansible-playbook main.yml --tags deploy` for one stack.