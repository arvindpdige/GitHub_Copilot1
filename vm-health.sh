#!/usr/bin/env bash

set -o pipefail

readonly HEALTH_THRESHOLD=60

get_cpu_utilization() {
    local user nice system idle iowait irq softirq steal
    local total_before idle_before total_after idle_after

    read -r _ user nice system idle iowait irq softirq steal _ < /proc/stat || {
        printf 'Unable to read CPU statistics from /proc/stat.\n' >&2
        return 1
    }
    total_before=$((user + nice + system + idle + iowait + irq + softirq + steal))
    idle_before=$((idle + iowait))

    sleep 1

    read -r _ user nice system idle iowait irq softirq steal _ < /proc/stat || {
        printf 'Unable to read CPU statistics from /proc/stat.\n' >&2
        return 1
    }
    total_after=$((user + nice + system + idle + iowait + irq + softirq + steal))
    idle_after=$((idle + iowait))

    if ((total_after <= total_before)); then
        printf 'Unable to calculate CPU utilization from /proc/stat.\n' >&2
        return 1
    fi

    awk -v total="$((total_after - total_before))" \
        -v idle="$((idle_after - idle_before))" \
        'BEGIN { printf "%.1f", 100 * (1 - idle / total) }'
}

get_memory_utilization() {
    awk '
        /^MemTotal:/ { total = $2 }
        /^MemAvailable:/ { available = $2 }
        END {
            if (total <= 0 || available < 0 || available > total) {
                exit 1
            }
            printf "%.1f", 100 * (1 - available / total)
        }
    ' /proc/meminfo || {
        printf 'Unable to calculate memory utilization from /proc/meminfo.\n' >&2
        return 1
    }
}

get_disk_utilization() {
    df --output=pcent / | awk '
        NR == 2 {
            usage = $1
            sub(/%$/, "", usage)
            if (usage !~ /^[0-9]+$/ || usage + 0 < 0 || usage + 0 > 100) {
                exit 1
            }
            print usage
            found = 1
        }
        END {
            if (!found) {
                exit 1
            }
        }
    ' || {
        printf 'Unable to calculate disk utilization for /.\n' >&2
        return 1
    }
}

is_healthy_percent() {
    awk -v value="$1" -v threshold="$HEALTH_THRESHOLD" \
        'BEGIN { exit !((value + 0) < (threshold + 0)) }'
}

is_valid_percent() {
    awk -v value="$1" \
        'BEGIN {
            if (value !~ /^[0-9]+([.][0-9]+)?$/) {
                exit 1
            }
            exit !((value + 0) >= 0 && (value + 0) <= 100)
        }'
}

main() {
    local explain=false cpu memory disk overall metric pair name

    if (($# > 1)) || { (($# == 1)) && [[ "$1" != explain ]]; }; then
        printf 'Usage: %s [explain]\n' "${0##*/}" >&2
        return 2
    fi
    if (($# == 1)); then
        explain=true
    fi

    cpu=$(get_cpu_utilization) || return 1
    memory=$(get_memory_utilization) || return 1
    disk=$(get_disk_utilization) || return 1

    for metric in "$cpu" "$memory" "$disk"; do
        if ! is_valid_percent "$metric"; then
            printf 'A utilization measurement was not a valid percentage: %s\n' "$metric" >&2
            return 1
        fi
    done

    printf 'CPU utilization: %s%%\n' "$cpu"
    printf 'Memory utilization: %s%%\n' "$memory"
    printf 'Disk utilization (/): %s%%\n' "$disk"

    if is_healthy_percent "$cpu" && is_healthy_percent "$memory" && is_healthy_percent "$disk"; then
        overall=healthy
        printf 'Overall health: Healthy\n'
    else
        overall=unhealthy
        printf 'Overall health: Not healthy\n'
    fi

    if [[ "$explain" == true ]]; then
        for pair in "CPU:$cpu" "Memory:$memory" "Disk:$disk"; do
            name=${pair%%:*}
            metric=${pair#*:}
            if is_healthy_percent "$metric"; then
                printf '%s: %s%% is below %s%%, so this metric is healthy.\n' \
                    "$name" "$metric" "$HEALTH_THRESHOLD"
            else
                printf '%s: %s%% is at or above %s%%, so this metric is not healthy.\n' \
                    "$name" "$metric" "$HEALTH_THRESHOLD"
            fi
        done
        if [[ "$overall" == healthy ]]; then
            printf 'Reason: All metrics are below %s%%.\n' "$HEALTH_THRESHOLD"
        else
            printf 'Reason: At least one metric is at or above %s%%.\n' "$HEALTH_THRESHOLD"
        fi
    fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
