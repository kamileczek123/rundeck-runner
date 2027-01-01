#!/bin/sh
# deploy_stack — deploy or undeploy ONE stack from the inventory repo, from the runner.
#
# Options arrive as separate argv entries (Rundeck interpolates ${option.x} into the
# exec line only); this script never builds a shell string out of them.
#
# Validation order (fail fast, one reason at a time):
#   1. required options present
#   2. stack not in the denylist (deploying it kills the job or its database)
#   3. action is deploy|undeploy, dry_run is true|false
#   4. secrets present (rendered at deploy from the secret store via stack_templates)
#   5. single execution at a time (flock)
#   6. inventory clone present / up to date; ref is an ancestor of origin/HEAD;
#      framework repo cloned / checked out at the pinned ref (option framework_ref)
#   7. ini file exists; stack exists in that ini's group_vars stacks.yml
#   8. run ansible-playbook with the runner overrides (see PROJECT.md / rel-spec)
set -eu

# Container configuration (compose `environment:`) reaches this ssh session through the
# file the entrypoint writes at container start; source it before reading the defaults.
if [ -f /home/runner/runner.env ]; then . /home/runner/runner.env; fi

DEPLOY_DIR=/home/runner/deploy
REPO="$DEPLOY_DIR/inventory"
# secrets rendered at deploy time by the inventory stack (stack_templates +
# infisical_secrets) into the bind-mounted secrets dir
SECRETS=/home/runner/secrets
LOCK="$DEPLOY_DIR/.deploy.lock"
# inventory repo: ANY git URL (GitHub, Gitea, mirror) via env; required
INVENTORY_URL="${RUNNER_INVENTORY_URL:-}"
# space-separated stack names the job must never deploy (runner's own stack etc.)
DENYLIST="${RUNNER_DENYLIST:-}"

host="" stacks_ini="" stack="" action="deploy" ref="origin/HEAD" dry_run="false" framework_ref="main"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --host)           host="$2";           shift 2 ;;
    --stacks-ini)     stacks_ini="$2";     shift 2 ;;
    --stack)          stack="$2";          shift 2 ;;
    --action)         action="$2";         shift 2 ;;
    --ref)            ref="$2";            shift 2 ;;
    --dry-run)        dry_run="$2";        shift 2 ;;
    --framework-ref)  framework_ref="$2"; shift 2 ;;
    *) echo "deploy_stack: unknown argument $1" >&2; exit 2 ;;
  esac
done

# 1. required options
[ -n "$host" ]       || { echo "deploy_stack: --host is required"       >&2; exit 2; }
[ -n "$stacks_ini" ] || { echo "deploy_stack: --stacks-ini is required" >&2; exit 2; }
[ -n "$stack" ]      || { echo "deploy_stack: --stack is required"      >&2; exit 2; }
[ -n "$INVENTORY_URL" ] || { echo "deploy_stack: RUNNER_INVENTORY_URL is required (any git URL of the inventory repo)" >&2; exit 2; }

# 2. denylist
for deny in $DENYLIST; do
  [ "$stack" != "$deny" ] || { echo "deploy_stack: stack '$stack' is on the denylist" >&2; exit 3; }
done

# 3. enums
case "$action" in deploy|undeploy) ;; *) echo "deploy_stack: bad --action '$action'" >&2; exit 2 ;; esac
case "$dry_run" in true|false) ;; *) echo "deploy_stack: bad --dry-run '$dry_run'" >&2; exit 2 ;; esac

# 4. secrets present (rendered at deploy from Infisical via stack_templates)
for f in "$SECRETS/vault_pass" "$SECRETS/git-credentials" "$SECRETS/infisical-credentials.yml"; do
  [ -f "$f" ] || { echo "deploy_stack: missing $f (rendered at deploy from Infisical via stack_templates)" >&2; exit 7; }
done

# 5. one execution at a time
mkdir -p "$DEPLOY_DIR"
exec 9>"$LOCK"
flock -n 9 || { echo "deploy_stack: another deploy is running" >&2; exit 4; }

# 6. clone + ref
if [ ! -d "$REPO/.git" ]; then
  git -c credential.helper="store --file=$SECRETS/git-credentials" clone "$INVENTORY_URL" "$REPO"
fi
git -c credential.helper="store --file=$SECRETS/git-credentials" -C "$REPO" fetch origin --prune --quiet
git -C "$REPO" merge-base --is-ancestor "$ref" origin/HEAD \
  || { echo "deploy_stack: ref '$ref' is not an ancestor of origin/HEAD" >&2; exit 5; }
git -C "$REPO" checkout --detach "$ref" --quiet

# 6b. framework roles (public GitHub repo; the inventory repo resolves
#     include_role: docker/compose through it). URL overridable for forks
#     (RUNNER_FRAMEWORK_URL); ref pinned per run (option framework_ref).
FW_URL="${RUNNER_FRAMEWORK_URL:-https://github.com/kamileczek123/container-stack-deployer.git}"
FW="$DEPLOY_DIR/container-stack-deployer"
if [ ! -d "$FW/.git" ]; then
  git clone --branch "$framework_ref" "$FW_URL" "$FW"
else
  git -C "$FW" fetch origin --prune --quiet
  git -C "$FW" checkout --detach "origin/$framework_ref" --quiet
fi

# 6c. runner-specific ansible.cfg: the repo cfg is Mac-oriented (become_ask_pass
#     prompts with no tty, vault_password_file and roles_path are Mac paths)
cat > /home/runner/ansible-runner.cfg <<'CFG'
[defaults]
roles_path = /home/runner/deploy/container-stack-deployer/roles
remote_user = root
gathering = smart
stdout_callback = default
result_format = yaml
[ssh_connection]
pipelining = True
ssh_args = -o ConnectTimeout=60 -o ConnectionAttempts=3 -o PreferredAuthentications=publickey -o StrictHostKeyChecking=accept-new
[privilege_escalation]
become = False
CFG
export ANSIBLE_CONFIG=/home/runner/ansible-runner.cfg

# 7. ini + stack present
[ -f "$REPO/ini/$stacks_ini.ini" ] || { echo "deploy_stack: ini '$stacks_ini' not found" >&2; exit 6; }
grep -q "name: $stack\$" "$REPO/group_vars/$stacks_ini/stacks.yml" \
  || { echo "deploy_stack: stack '$stack' not in group_vars/$stacks_ini/stacks.yml" >&2; exit 6; }

# 8. run
cd "$REPO"
tags="deploy"
[ "$action" = "undeploy" ] && tags="undeploy,prune"
check=""
[ "$dry_run" = "true" ] && check="--check --diff"

echo "deploy_stack: host=$host stacks_ini=$stacks_ini stack=$stack action=$action ref=$ref dry_run=$dry_run"
# shellcheck disable=SC2086  # $check is intentionally word-split
ansible-playbook ./main.yml -i "./ini/$stacks_ini.ini" --tags "$tags" $check \
  -e "{\"host\": \"$host\", \"containers\": [\"$stack\"], \"fetch_stack_files\": [], \"ansible_become\": false, \"ansible_user\": \"root\", \"infisical_credentials_file\": \"$SECRETS/infisical-credentials.yml\"}" \
  --vault-password-file "$SECRETS/vault_pass"

echo "deploy_stack: done ($host/$stack/$action)"