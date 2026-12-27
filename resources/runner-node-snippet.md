# runner node definition for resources.yml (repo `example/rundeck`)

Add this node to `/home/rundeck/server/data/resources.yml` (copied by hand, owner decision Q1).
The `deploy_stack` job filters on the nodename `rundeck-runner-example` (literal filter, per the
acme_cf convention — option-built filters proved unreliable).

```yaml
rundeck-runner-example:
  node-enabled: true
  osFamily: unix
  osName: Linux
  description: deploy runner (Ansible toolchain, second service of the rundeck stack)
  tags: deploy-runner
  nodename: rundeck-runner-example
  hostname: rundeck-runner-example
  username: runner
  ssh-key-storage-path: keys/rundeck-rsa-rsa
```

## First SSH trust (Rundeck server -> runner)

The runner's host keys are persisted in a volume and generated on first start. Rundeck must
trust them before the job can dispatch. ONE command (owner runs it on target.example, after the
runner service is up):

```bash
docker exec rundeck sh -c 'ssh-keyscan -H rundeck-runner-example 2>/dev/null >> /home/rundeck/.ssh/known_hosts'
```

## Target-host attributes (stacks-deploy / stacks-ini)

The job does NOT read node attributes for the target: options `host` and `stacks_ini` carry them
(owner decision: option values, validated inside the script — ini file + stack presence).
Only hosts that should be deployable get the attributes in resources.yml:

```yaml
# per deployable host node:
stacks-deploy: true
stacks-ini: <domain>/<host>   # e.g. xx/example -> ini/xx/example.ini
```

`juno.pa` and `kmbp16.pa` stay OUT (Q3/Q4). The `prod1.pa` / `ampf.fr` mapping (Q2):
- `prod1.barti.uk` is a DIFFERENT machine than `prod1.pa` → skip (no node for `prod1.barti.uk`).
- `ampf.fr` = `fr.pyknix.com` (same machine) → node `ampf.fr` has SSH hostname `fr.pyknix.com:25422`.