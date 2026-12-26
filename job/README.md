# job/ — Rundeck `deploy_stack`

Content comes in the next step (`.rel01` scope 9). Planned shape (from the runner plan §2.5):

- `deploy_stack.yaml` — job in group `deploy`, stable UUID, `executionEnabled`.
- `deploy_stack.sh` — flock against concurrent deploys; validation order: host has the
  `containers-deploy` attribute, stack not in the denylist (`rundeck`, `n8n`, `pgsql-example`),
  ref is an ancestor of `origin/master`; options `host`, `stack`, `action`, `ref`, `dry_run`;
  no shell interpolation of job options.
- `manual_first_stacks.yml` — first stacks deployed manually before the job exists.
- `README.md` — how the job is imported (SCM) and run.

Notification (n8n webhook) stays DISABLED until the n8n side exists; the webhook URL is read
from a Rundeck Key Storage path, never hardcoded.