#!/usr/bin/env bash
# Runs bench/small_queries.py at each network delay, for one or more Python
# environments with the Orkidea driver installed, as LABEL=PYTHON pairs:
#
#   bench/small_queries.sh 0.5.1=/tmp/v051/bin/python 0.5.2=.venv/bin/python
#
# The delay is added as in bench/network.sh (0, 1, and 20 ms) and removed on
# exit. Results go to bench/results-small-queries.json.
set -euo pipefail

bench="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
container="${ORKIDEA_LAB_CONTAINER:-orkidea-lab}"
[[ $# -gt 0 ]] || { echo "usage: $0 LABEL=PYTHON..." >&2; exit 2; }

set -a
# shellcheck source=/dev/null
. "$bench/../lab/.lab.env"
set +a

netem() {
    docker run --rm --net "container:$container" --cap-add NET_ADMIN alpine:3.20 \
        sh -c "apk add -q iproute2 >/dev/null && tc qdisc del dev eth0 root 2>/dev/null; $1"
}
trap 'netem true' EXIT

out="$bench/results-small-queries.json"
echo "[" >"$out"
first=1
for delay in 0 1 20; do
    case "$delay" in
        0) netem true; queries=300 ;;
        1) netem "tc qdisc add dev eth0 root netem delay 1ms"; queries=100 ;;
        20) netem "tc qdisc add dev eth0 root netem delay 20ms"; queries=15 ;;
    esac
    for pair in "$@"; do
        label="${pair%%=*}"
        result="$("${pair#*=}" "$bench/small_queries.py" "$queries")"
        echo "$delay ms, $label: $result"
        [[ $first == 1 ]] || echo "," >>"$out"
        first=0
        printf '{"delay_ms": %s, "driver": "%s", "ms_per_query": %s}' \
            "$delay" "$label" "$result" >>"$out"
    done
done
printf '\n]\n' >>"$out"
