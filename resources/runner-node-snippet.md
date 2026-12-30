# runner node definition for resources.yml

Add this node to your Rundeck server's `resources.yml`. The `deploy_stack` job filters on the
nodename `rundeck-runner-<host>` (literal filter — option-built filters proved unreliable).

```yaml
rundeck-runner-<host>:
  node-enabled: true
  osFamily: unix
  osName: Linux
  description: deploy runner (Ansible toolchain, second service of the rundeck stack)
  tags: deploy-runner
  nodename: rundeck-runner-<host>
  hostname: rundeck-runner-<host>
  username: runner
  ssh-key-storage-path: <key-storage-path>
  ssh-known-hosts-file: /home/rundeck/.ssh/known_hosts_runner_rundeck-runner-<host>
  ssh-strict-host-key-checking: 'true'
```

## SSH trust (Rundeck server -> runner)

With the pinned host key design (see `docs/ARCHITECTURE.md`) NO manual keyscan is needed: the
runner's ed25519 host key is rendered from the secret store at stack deploy time, and its public
half into the per-runner `known_hosts` file referenced by `ssh-known-hosts-file` above. The
Rundeck server verifies the runner against that file only (`ssh-strict-host-key-checking`).

If you run WITHOUT the pinned key (host keys generated at first start), trust them once after
the runner service is up:

```bash
docker exec rundeck sh -c 'ssh-keygen -R rundeck-runner-<host>; ssh-keyscan -H rundeck-runner-<host> >> /home/rundeck/.ssh/known_hosts'
```

## Target-host attributes (stacks-deploy / stacks-ini)

The job does NOT read node attributes for the target: options `host` and `stacks_ini` carry them
(validated inside the script — ini file + stack presence). Only hosts that should be deployable
get the attributes in resources.yml:

```yaml
# per deployable host node:
stacks-deploy: true
stacks-ini: <domain>/<host>   # e.g. pa/web01 -> ini/pa/web01.ini
```