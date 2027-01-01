# job/ — Rundeck `deploy_stack`

| File | What |
| --- | --- |
| `deploy_stack.yaml` | the job: single node per runner (`rundeck-runner-<host>`), options host/stacks_ini/stack/action/ref/dry_run/framework_ref, no schedule (manual + API), no notification until the notifier exists |
| `deploy_stack.sh` | the script: flock, validation order 1–7, ansible-playbook with the runner overrides |
| `manual_first_stacks.yml` | stacks deployed by hand while migrating to the job (empty now) |

## Backend repos

The job executes two repos cloned inside the runner: the **inventory repo** (playbook +
inventory, private) and the **framework repo**
[`kamileczek123/container-stack-deployer`](https://github.com/kamileczek123/container-stack-deployer)
(public roles `common`/`compose`/`docker`/`backup`, resolved through `roles_path`). The
framework ref is pinned per run with the option `framework_ref` (default `main`); the URL is
overridable with `RUNNER_FRAMEWORK_URL` for forks or other frameworks.

## How it runs

Rundeck dispatches to the single node of the runner (literal filter on the nodename;
`successOnEmptyNodeFilter: false` fails on an empty filter). The script lives in the image at
`/usr/local/bin/deploy_stack.sh` (COPY from `job/`, build context = repo root). Options are
passed as separate argv entries; the script never builds a shell string out of them.

## Secrets (deploy-time rendering from the secret store)

The runner credentials are NOT in the image and NOT typed by hand: the inventory stack
declaration for the runner (`files/<domain>/<host>/<runner>/vars.yml`) declares the secret-store
source (project, environment, path) and `stack_templates` render the files into the host secrets
dir (0600, runner-owned), bind-mounted as `/home/runner/secrets` in the container:

| rendered file | secret-store key |
| --- | --- |
| `vault_pass` | `ansible_vault_pass` (byte-exact, no added newline) |
| `git-credentials` | `git_credentials` (git credential store line; any git host) |
| `infisical-credentials.yml` | `infisical_client_id` + `infisical_client_secret` |

Rotation = update the secret in the store and re-run the stack deploy. `deploy_stack.sh`
re-checks the files (validation step 4) and fails with a clear message if absent.

## Validation order (deploy_stack.sh)

1. required options present (host, stacks_ini, stack)
2. stack not in the denylist (the runner's own stack and other critical stacks)
3. action ∈ {deploy, undeploy}; dry_run ∈ {true, false}
4. flock — one execution at a time
5. clone present / fetched (with the git credential helper); `ref` is an ancestor of `origin/master`
6. `ini/<stacks_ini>.ini` exists; stack present in `group_vars/<stacks_ini>/stacks.yml`
7. `ansible-playbook ./main.yml -i ini/<stacks_ini>.ini --tags deploy|undeploy,prune [--check --diff]`
   with overrides: `fetch_stack_files: []`, `ansible_become: false`, `ansible_user: root`,
   secret-store credentials file, `--vault-password-file /home/runner/secrets/vault_pass`

The target host is NOT resolved from node attributes: options `host` and `stacks_ini` carry them,
validated inside the script (point 6). Only deployable hosts get the `stacks-deploy` /
`stacks-ini` attributes in resources.yml — see `../resources/runner-node-snippet.md`.

## Notification (notifier, e.g. n8n)

DISABLED until the notifier side exists. When it exists: read the webhook URL from a Rundeck
Key Storage path (never hardcoded) and add a `notification` block to the job.

## Import

SCM project importing `job/deploy_stack.yaml` from this repo; resources from the Rundeck
server's `resources.yml`. The node snippet is in `../resources/runner-node-snippet.md`.