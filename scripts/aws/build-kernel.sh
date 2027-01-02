#!/usr/bin/env bash
set -euo pipefail

# Build the kernel on one AWS Spot machine and delete the machine. See README.md.
#   build-kernel.sh build -N <output directory> [<folder> <arguments>]...
#   build-kernel.sh jobs <folder> <arguments> [<folder> <arguments>]...
#   build-kernel.sh check      list what is left in the account from this script
#   build-kernel.sh purge      delete it
# MESA=1 builds Mesa on the same machine after the kernel. The folders are other builds, see README.md.

REGION="${REGION:-ap-south-1}"
TARGETS="${TARGETS:-m8g.8xlarge:b m8g.8xlarge:c c8g.8xlarge:c c8g.8xlarge:b c8g.8xlarge:a}"
MAX_PRICE="${MAX_PRICE:-0.60}"
MAX_MINUTES="${MAX_MINUTES:-90}"
DISK_GB="${DISK_GB:-100}"
SSH_PORT="${SSH_PORT:-}"
MESA="${MESA:-0}"
UBUNTU_CONFIG="${UBUNTU_CONFIG:-/usr/src/linux-headers-7.0.0-30-generic/.config}"
TAG=glymur-kernel-build
IMAGE=/aws/service/canonical/ubuntu/server/26.04/stable/current/arm64/hvm/ebs-gp3/ami-id

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export MSYS_NO_PATHCONV=1 AWS_PAGER=""
ec2() { aws ec2 --region "$REGION" --output text "$@" | tr -d '\r'; }
native() { if command -v cygpath >/dev/null; then cygpath -w "$1"; else printf '%s' "$1"; fi; }
say() { printf '%s  %s\n' "$(date +%T)" "$*"; }

instances() {
    ec2 describe-instances --filters "Name=tag:Name,Values=$TAG" \
        "Name=instance-state-name,Values=pending,running,shutting-down,stopping,stopped" \
        --query 'Reservations[].Instances[].InstanceId'
}
volumes() { ec2 describe-volumes --filters "Name=tag:Name,Values=$TAG" --query 'Volumes[].VolumeId'; }
groups_() { ec2 describe-security-groups --filters "Name=group-name,Values=$TAG-*" --query 'SecurityGroups[].GroupId'; }
requests() {
    ec2 describe-spot-instance-requests --filters "Name=tag:Name,Values=$TAG" \
        "Name=state,Values=open,active" --query 'SpotInstanceRequests[].SpotInstanceRequestId'
}

check() {
    local i v g r
    i="$(instances)"; v="$(volumes)"; g="$(groups_)"; r="$(requests)"
    if [ -z "$i$v$g$r" ]; then say "nothing is left in $REGION"; return 0; fi
    say "LEFT in $REGION: machines [$i] disks [$v] firewall groups [$g] spot requests [$r]"
    return 1
}

purge() {
    local ids g v
    ids="$(instances)"
    if [ -n "$ids" ]; then
        # shellcheck disable=SC2086
        ec2 terminate-instances --instance-ids $ids --query 'TerminatingInstances[].CurrentState.Name' >/dev/null
        say "deleting the machine"
        # shellcheck disable=SC2086
        ec2 wait instance-terminated --instance-ids $ids
    fi
    for g in $(requests); do ec2 cancel-spot-instance-requests --spot-instance-request-ids "$g" >/dev/null || true; done
    for v in $(volumes); do ec2 delete-volume --volume-id "$v" >/dev/null || true; done
    for g in $(groups_); do ec2 delete-security-group --group-id "$g" >/dev/null || true; done
    check
}

# The port for SSH: 22, or 443 where the network blocks 22.
pick_port() {
    [ -z "$SSH_PORT" ] || return 0
    if timeout 8 bash -c 'exec 3<>/dev/tcp/github.com/22; head -c 4 <&3' 2>/dev/null | grep -q SSH-; then
        SSH_PORT=22
    elif timeout 8 bash -c 'exec 3<>/dev/tcp/ssh.github.com/443; head -c 4 <&3' 2>/dev/null | grep -q SSH-; then
        SSH_PORT=443
    else
        return 1
    fi
}

# Lets this computer's address in, again when it has changed (mobile networks).
me=''
allow_me() {
    local now
    now="$(curl -fsS -m 10 https://checkip.amazonaws.com | tr -d '\r\n')" || return 0
    [ "$now" != "$me" ] || return 0
    me="$now"
    ec2 authorize-security-group-ingress --group-id "$1" --protocol tcp --port "$SSH_PORT" --cidr "$me/32" >/dev/null 2>&1 || true
}

# Waits until a state file on the machine says "ended with CODE", and says every new line.
wait_for() {
    local last=''
    while :; do
        sleep 15
        state="$("${SSH[@]}" "cat $1" 2>/dev/null || echo 'no answer')"
        [ "$state" = "$last" ] || { say "$state"; last="$state"; }
        case "$state" in
            *'ended with '*) return 0 ;;
            'no answer') allow_me "$group"
                [ -n "$(instances)" ] || { say 'the machine is gone (taken back or timed out)'; return 1; } ;;
        esac
        [ $((SECONDS - t0)) -lt $((MAX_MINUTES * 60)) ] || { say 'out of time'; return 1; }
    done
}

check_jobs() {
    [ $(($# % 2)) -eq 0 ] || { echo 'each folder needs its arguments, in one word or in quotes' >&2; exit 2; }
    while [ $# -gt 0 ]; do
        [ -f "$1/run.sh" ] || { echo "no run.sh in $1" >&2; exit 2; }
        [[ "$2" =~ ^[A-Za-z0-9._\ -]+$ ]] || { echo "odd arguments: $2" >&2; exit 2; }
        shift 2
    done
}

# One other build: run.sh and the archives beside it go to the machine; result.tar.* and run.log come back,
# also after a failure. A folder that changes meanwhile is not run.
run_job() {
    local dir="$1" args="$2" there="$3" sums
    sums="$(cd "$dir" && find . -maxdepth 1 -type f \( -name run.sh -o -name '*.tar.*' \) ! -name 'result.tar.*' \
        -exec sha256sum {} + | sed 's/ \*/  /')"
    cut -c67- <<<"$sums" | tar -C "$dir" -cf - -T - | "${SSH[@]}" "mkdir -p $there && tar -xmf - -C $there" || return 1
    "${SSH[@]}" "cd $there && sha256sum --quiet -c -" <<<"$sums" || { say 'its files changed on the way'; return 1; }
    "${SSH[@]}" "cd $there; nohup bash run.sh $args >run.log 2>&1 </dev/null & sleep 1"
    wait_for "$there/state" || return 1
    sums="$("${SSH[@]}" "cd $there && find . -maxdepth 1 \( -name run.log -o -name 'result.tar.*' \) -exec sha256sum {} +")"
    cut -c67- <<<"$sums" | "${SSH[@]}" "cd $there && tar -cf - -T -" 2>/dev/null | tar -xf - -C "$dir" || return 1
    (cd "$dir" && sha256sum --quiet -c -) <<<"$sums" || return 1
    case "$state" in *'ended with 0'*) ;; *) return 1 ;; esac
}

build() {
    local suffix="$1" out="$2" work id="" ip group image target type zone t0 state price minutes up n=0 failed=''
    shift 2
    check_jobs "$@"
    if [ "$suffix" != none ]; then
        case "$suffix" in -[0-9A-Za-z]*) ;; *) echo 'the number must start with -, like -40' >&2; exit 2 ;; esac
        [ -f "$UBUNTU_CONFIG" ] || { echo "no Ubuntu configuration at $UBUNTU_CONFIG (set UBUNTU_CONFIG)" >&2; exit 1; }
        [ -d "$REPO/patches/kernel" ] && [ -d "$REPO/dts/qcom" ] ||
            { echo 'sub-repositories missing; run: git submodule update --init' >&2; exit 1; }
    fi
    pick_port || { echo 'this network blocks SSH on ports 22 and 443; use another one' >&2; exit 1; }
    say "SSH on port $SSH_PORT"
    check || { echo 'run "purge" first' >&2; exit 1; }
    [ "$suffix" = none ] || mkdir -p "$out"
    work="$(mktemp -d)"
    # shellcheck disable=SC2064
    trap "trap - EXIT; rm -rf '$work'; purge || say 'CHECK THE AWS CONSOLE: something is left'" EXIT
    trap 'exit 130' INT TERM HUP

    ssh-keygen -q -t ed25519 -N '' -C "$TAG" -f "$work/key"
    ssh-keygen -q -t ed25519 -N '' -C "$TAG" -f "$work/host"
    # Two timers on the machine delete it even if this computer goes away.
    # --no-block: waiting here would hold up the machine's own start.
    {
        echo '#cloud-config'
        echo 'bootcmd:'
        echo "  - [systemd-run, --no-block, --unit=purge-timer, --on-active=${MAX_MINUTES}min, --timer-property=DefaultDependencies=no, systemctl, poweroff, --force]"
        echo 'runcmd:'
        echo "  - [shutdown, -P, '+$MAX_MINUTES']"
        if [ "$SSH_PORT" != 22 ]; then
            # ssh.socket takes its port from sshd_config when units are reloaded
            echo '  - [systemctl, daemon-reload]'
            echo '  - [sh, -c, "if systemctl -q is-enabled ssh.socket; then systemctl restart ssh.socket; else systemctl restart ssh; fi"]'
            echo 'write_files:'
            echo '  - path: /etc/ssh/sshd_config.d/10-port.conf'
            echo "    content: \"Port $SSH_PORT\\n\""
        fi
        echo 'ssh_deletekeys: true'
        echo 'ssh_keys:'
        echo '  ed25519_private: |'
        sed 's/^/    /' "$work/host"
        echo "  ed25519_public: $(cat "$work/host.pub")"
        echo 'ssh_authorized_keys:'
        echo "  - $(cat "$work/key.pub")"
    } >"$work/user-data"

    image="$(aws ssm get-parameter --region "$REGION" --name "$IMAGE" --query Parameter.Value --output text | tr -d '\r')"
    group="$(ec2 create-security-group --group-name "$TAG-$(date +%s)" --description "ssh from one address" --query GroupId)"
    allow_me "$group"

    for target in $TARGETS; do
        type="${target%%:*}"; zone="$REGION${target##*:}"
        if id="$(ec2 run-instances --image-id "$image" --instance-type "$type" --count 1 \
            --placement "AvailabilityZone=$zone" --security-group-ids "$group" \
            --instance-initiated-shutdown-behavior terminate \
            --instance-market-options "{\"MarketType\":\"spot\",\"SpotOptions\":{\"MaxPrice\":\"$MAX_PRICE\",\"SpotInstanceType\":\"one-time\",\"InstanceInterruptionBehavior\":\"terminate\"}}" \
            --block-device-mappings "[{\"DeviceName\":\"/dev/sda1\",\"Ebs\":{\"VolumeSize\":$DISK_GB,\"VolumeType\":\"gp3\",\"DeleteOnTermination\":true}}]" \
            --metadata-options HttpTokens=required \
            --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$TAG}]" \
            "ResourceType=volume,Tags=[{Key=Name,Value=$TAG}]" \
            "ResourceType=spot-instances-request,Tags=[{Key=Name,Value=$TAG}]" \
            --user-data "file://$(native "$work/user-data")" \
            --query 'Instances[0].InstanceId' 2>"$work/err")" && [ -n "$id" ]; then
            break
        fi
        id=""
        say "no $type in $zone: $(grep -oE '\([A-Za-z]+\)' "$work/err" | head -1)"
    done
    [ -n "$id" ] || { sed -E 's/[0-9]{12}/<account>/g' "$work/err" >&2; echo 'no Spot machine available' >&2; exit 1; }
    t0=$SECONDS
    price="$(ec2 describe-spot-price-history --instance-types "$type" --availability-zone "$zone" \
        --product-descriptions Linux/UNIX --start-time "$(date -u +%FT%TZ)" --query 'SpotPriceHistory[0].SpotPrice')"
    say "started $type in $zone, \$$price an hour; deletes itself after $MAX_MINUTES minutes"
    ec2 wait instance-running --instance-ids "$id"
    ip="$(ec2 describe-instances --instance-ids "$id" --query 'Reservations[0].Instances[0].PublicIpAddress')"
    printf '[%s]:%s %s\n' "$ip" "$SSH_PORT" "$(cut -d' ' -f1,2 "$work/host.pub")" >"$work/known"
    [ "$SSH_PORT" != 22 ] || printf '%s %s\n' "$ip" "$(cut -d' ' -f1,2 "$work/host.pub")" >"$work/known"
    SSH=(/usr/bin/ssh -F /dev/null -p "$SSH_PORT" -i "$work/key" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10
         -o StrictHostKeyChecking=yes -o "UserKnownHostsFile=$work/known" -o ServerAliveInterval=15 "ubuntu@$ip")
    up=''
    for _ in $(seq 24); do "${SSH[@]}" true 2>"$work/err" && { up=1; break; }; allow_me "$group"; sleep 5; done
    [ -n "$up" ] || { say "no connection: $(tail -1 "$work/err")"; exit 1; }
    "${SSH[@]}" 'timeout 120 cloud-init status --wait >/dev/null 2>&1
        systemctl is-active purge-timer.timer && test -e /run/systemd/shutdown/scheduled' >/dev/null ||
        { say 'the self-delete timers are not set'; exit 1; }
    say 'connected; both self-delete timers are set'

    if [ "$suffix" != none ]; then
        # Only files that git knows or would add, from the three places the build needs.
        (cd "$REPO" && { git ls-files -co --exclude-standard scripts/linux scripts/aws
            git -C dts ls-files -co --exclude-standard | sed 's#^#dts/#'
            git -C patches ls-files -co --exclude-standard kernel | sed 's#^#patches/#'; } |
            while read -r f; do [ -f "$f" ] && echo "$f"; done | tar -czf - -T -) |
            "${SSH[@]}" 'mkdir -p build/repo && tar -xzf - -C build/repo'
        gzip -c "$UBUNTU_CONFIG" | "${SSH[@]}" 'gzip -d >build/ubuntu.config'
        "${SSH[@]}" "nohup bash build/repo/scripts/aws/build-job.sh '$suffix' '$MESA' >build/job.log 2>&1 </dev/null &"
        wait_for build/state || exit 1
        "${SSH[@]}" 'cd build && tar -cf - job.log mem.log $(ls -d result 2>/dev/null)' | tar -xf - -C "$out"
        case "$state" in *' ended with 0 '*) ;; *) tail -25 "$out/job.log"; say 'the build failed'; exit 1 ;; esac
        (cd "$out/result" && sha256sum -c SHA256SUMS)
    fi
    while [ $# -gt 0 ]; do
        n=$((n + 1))
        say "job $n: $(basename "$1") $2"
        if run_job "$1" "$2" "jobs/$n"; then say "job $n: its files are back"; else failed="$failed $(basename "$1")"; say "job $n FAILED"; fi
        shift 2
    done
    minutes=$(((SECONDS - t0 + 59) / 60))
    say "finished: $minutes minutes, about \$$(awk -v m="$minutes" -v p="$price" 'BEGIN{printf "%.2f", m/60*(p+0.02)}')"
    [ -z "$failed" ] || { say "failed:$failed"; exit 1; }
}

case "${1:-}" in
    build) [ $# -ge 3 ] || { sed -n '4,9p' "$0"; exit 2; }; shift; build "$@" ;;
    jobs) [ $# -ge 3 ] || { sed -n '4,9p' "$0"; exit 2; }; shift; build none . "$@" ;;
    check) check ;;
    purge) purge ;;
    *) sed -n '4,9p' "$0"; exit 2 ;;
esac
