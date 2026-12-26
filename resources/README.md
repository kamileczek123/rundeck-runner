# resources/ — containers-deploy attributes

Fragment to add to the Rundeck `resources.yml` (repo `example/rundeck`) so the `deploy_stack`
job knows which hosts may deploy:

```yaml
# per deployable host node:
containers-deploy: true
containers-ini: <domain>/<host>   # e.g. xx/example -> ini/xx/example.ini
```

Rules:

- `juno.pa` and `kmbp16.pa` stay OUT (owner decisions Q3/Q4).
- `prod1.pa` / `ampf.fr` mapping (Q2) is UNRESOLVED — propose the exact ini↔resources mapping
  and ask the owner before writing it.
- The attributes are copied by hand into `resources.yml` (owner decision Q1); this directory
  holds the fragment and the rule, not the live file.