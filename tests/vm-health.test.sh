#!/usr/bin/env bash

set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=../vm-health.sh
source "$script_dir/vm-health.sh"

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

assert_output_contains() {
    local output=$1
    local expected=$2

    [[ "$output" == *"$expected"* ]] || fail "Expected output to contain: $expected"
}

is_healthy_percent 59.9 || fail '59.9% should be healthy'
is_healthy_percent 60 && fail '60% should not be healthy'

get_cpu_utilization() { printf '%s' "$TEST_CPU"; }
get_memory_utilization() { printf '%s' "$TEST_MEMORY"; }
get_disk_utilization() { printf '%s' "$TEST_DISK"; }

TEST_CPU=59.9
TEST_MEMORY=20
TEST_DISK=59
output=$(main explain)
assert_output_contains "$output" 'Overall health: Healthy'
assert_output_contains "$output" 'CPU: 59.9% is below 60%, so this metric is healthy.'
assert_output_contains "$output" 'Reason: All metrics are below 60%.'

TEST_CPU=20
TEST_MEMORY=60
TEST_DISK=10
output=$(main explain)
assert_output_contains "$output" 'Overall health: Not healthy'
assert_output_contains "$output" 'Memory: 60% is at or above 60%, so this metric is not healthy.'
assert_output_contains "$output" 'Reason: At least one metric is at or above 60%.'

TEST_CPU=20
TEST_MEMORY=30
TEST_DISK=90
output=$(main)
assert_output_contains "$output" 'Overall health: Not healthy'
if [[ "$output" == *'Reason:'* ]]; then
    fail 'Explanation should not be printed unless requested'
fi

if main invalid >/dev/null 2>&1; then
    fail 'An unsupported argument should fail'
fi

printf 'All VM health tests passed.\n'
