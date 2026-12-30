# resources/ — deployable-host attributes

Fragment to add to your Rundeck server's `resources.yml` so the `deploy_stack` job knows which
hosts may deploy:

```yaml
# per deployable host node:
stacks-deploy: true
stacks-ini: <domain>/<host>   # e.g. pa/web01 -> ini/pa/web01.ini
```

Rules:

- Only hosts that should be deployable get the attributes; workstations and non-docker hosts
  stay out.
- The attributes are copied by hand into `resources.yml`; this directory holds the fragment and
  the rule, not the live file.
- The runner node itself (and its `ssh-known-hosts-file` / `ssh-strict-host-key-checking`) is in
  `runner-node-snippet.md`.