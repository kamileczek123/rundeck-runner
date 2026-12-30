# Adding layers

A "layer" is an automation domain executed through the runner. The containers layer (Ansible
playbooks from the inventory repo) is the first one; the runner image and job are designed so
more domains can be added without touching the toolchain image.

## What a layer needs

1. **A job** (or extra steps in `deploy_stack`): validation specific to the domain, then the
   execution command. Sibling jobs share the image and the node; steps inside `deploy_stack.sh`
   are for domains that reuse the same inventory repo.
2. **Execution tooling** in the image if the domain needs more than git+ssh+ansible: extend
   `build/Dockerfile` (packages, CLIs) and cut a new tag. Keep the image toolchain-only — no
   inventory, no secrets, no host names.
3. **Credentials** through the same model: rendered at stack deploy time from the secret store
   into the secrets dir (0600, runner-owned), never baked in, never typed by hand.
4. **A denylist entry** for any stack the layer must never deploy through this job (the runner's
   own stack always stays denied).

## Extension points in `deploy_stack.sh`

- Validation order (steps 1–7): add domain checks where they belong (options, denylist, refs,
  inventory presence).
- The framework clone (step 6b): `RUNNER_FRAMEWORK_URL` points the runner at another framework
  or fork; the job option `framework_ref` pins the ref per run. A layer with its own framework
  uses both instead of editing the script.
- The generated runner-local ansible config (`ANSIBLE_CONFIG`): `roles_path`, ssh args, become
  settings — per-domain overrides go here, not into the inventory repo's config.
- The final `ansible-playbook` invocation: overrides (`-e`, `--vault-password-file`, `--check`)
  are assembled there; a layer adds its own overrides.

## Planned layers (examples, not commitments)

| Layer | Tooling | Notes |
| --- | --- | --- |
| containers (today) | ansible + inventory repo | the `deploy_stack` job as shipped |
| n8n | Rundeck API webhook from n8n | triggers jobs, not a new toolchain; notification block added to the job |
| linux machines | ansible (machines inventory) | sibling job or extra steps; same image |
| firewall configs (e.g. FreshTomato) | vendor CLIs / ansible | extra packages in the image if needed |
| terraform | terraform CLI + state backend | sibling job; state credentials through the secret-store model |

## Rules

- Layers never share secrets across domains: one secret-store folder per runner stack.
- A layer that changes the image gets a new tag and a CHANGELOG entry.
- Every layer is documented in `job/README.md` (options, validation order, overrides).
- The runner stays triggerable by anything that can call the Rundeck API (UI, n8n, cron) — no
  layer may add a human-only step.