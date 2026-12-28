# job/ — Rundeck `deploy_stack`

| File | What |
| --- | --- |
| `deploy_stack.yaml` | the job: single node `rundeck-runner-example`, options host/stacks_ini/stack/action/ref/dry_run, no schedule (manual + API), no notification until n8n exists |
| `deploy_stack.sh` | the script: flock, validation order 1–7, ansible-playbook with the runner overrides |
| `manual_first_stacks.yml` | stacks deployed by hand while migrating to the job (empty now) |

## How it runs

Rundeck dispatches to the single node `rundeck-runner-example` (literal filter, per the acme_cf
convention; `successOnEmptyNodeFilter: false` fails on an empty filter). The script lives in
the image at `/usr/local/bin/deploy_stack.sh` (COPY from `job/`, build context = repo root).
Options are passed as separate argv entries; the script never builds a shell string out of them.

## Secrets bootstrap (Infisical -> container-internal files)

No secret lives on the host except ONE bootstrap file (bind mount, dir 0700 / file 0600,
owner 1000): `/home/runner/secrets/infisical-bootstrap.yml`:

```yaml
site_url: https://<infisical>
project_id: <uuid>
environment: <slug>
secret_path: /xx/example/rundeck-runner-example   # folder path; default "/"
client_id: <machine identity client id>
client_secret: <machine identity client secret>
```

At container start the entrypoint logs in (universal auth, `POST /api/v1/auth/universal-auth/login`),
fetches three secrets (`ansible_vault_pass`, `gitea_credentials`, `infisical_credentials_yml`) from
`GET /api/v4/secrets/<name>?projectId=…&environment=…` and writes them verbatim into the
container layer (NOT the bind mount), chmod 600 runner:runner:
`/home/runner/.vault_pass`, `/home/runner/.gitea-credentials`,
`/home/runner/.infisical-credentials.yml`. Missing bootstrap => warn and continue;
bootstrap present but fetch fails => the container dies loudly. `deploy_stack.sh` re-checks
the three files (validation step 4) and fails with a clear message if absent.

## Validation order (deploy_stack.sh)

1. required options present (host, stacks_ini, stack)
2. stack not in the denylist: `rundeck`, `n8n`, `pgsql-example`
3. action ∈ {deploy, undeploy}; dry_run ∈ {true, false}
4. flock — one execution at a time
5. clone present / fetched; `ref` is an ancestor of `origin/master`
6. `ini/<stacks_ini>.ini` exists; stack present in `group_vars/<stacks_ini>/stacks.yml`
7. `ansible-playbook ./main.yml -i ini/<stacks_ini>.ini --tags deploy|undeploy,prune [--check --diff]`
   with overrides: `fetch_stack_files: []`, `ansible_become: false`, `ansible_user: root`,
   `infisical_credentials_file=/home/runner/secrets/infisical-credentials.yml`,
   `--vault-password-file /home/runner/secrets/vault_pass`

The target host is NOT resolved from node attributes: options `host` and `stacks_ini` carry them
(owner decision), validated inside the script (points 6). Only deployable hosts get the
`stacks-deploy` / `stacks-ini` attributes in resources.yml — see
`../resources/runner-node-snippet.md`.

## Notification (n8n)

DISABLED until the n8n side exists (owner decision Q8). When it exists: read the webhook URL
from a Rundeck Key Storage path (never hardcoded) and add a `notification` block to the job.

## Import

SCM project `deploy` (meta-configs in repo `example/rundeck`, `deploy/meta-configs/`), resources
from the same `/home/rundeck/server/data/resources.yml`. The node snippet and the first SSH
trust command are in `../resources/runner-node-snippet.md`.