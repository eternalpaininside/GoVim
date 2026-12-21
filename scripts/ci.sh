#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LOG_DIR="$ROOT_DIR/artifacts/ci"
JOBS="${JOBS:-2}"

source "$SCRIPT_DIR/lib/output.sh"
cd "$ROOT_DIR"
mkdir -p "$LOG_DIR"

run_check() {
	local stage_name="$1"
	local log_file="${LOG_DIR}/${2}.log"
	shift 2

	local start="$SECONDS"
	local status=0

	"$@" > "$log_file" 2>&1 || status=$?
	local duration=$((SECONDS - start))

	if [[ "$status" -eq 0 ]]; then
		print_success "$stage_name (${duration}s)"
	else
		print_error "$stage_name (${duration}s, exit code: ${status})"
		cat "$log_file" >&2
	fi

	return "$status"
}

run_stage() {
	if [[ ! "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
		print_error "JOBS must be positive integer: ${JOBS}"
		return 1
	fi

	if [[ "$#" -lt 4 ]]; then
		print_error "Mismatch arguments count: got ${#}, need >=4"
		return 1
	fi

	local pids=()
	local check=()
	local stage_name="$1"
	shift

	print_separator
	print_info "$stage_name"
	print_separator


	if [[ "${!#}" != "--" ]]; then
		set -- "$@" "--"
	fi

	local status=0
	while [[ "$#" -gt 0 ]]; do
		if [[ "$1" == "--" ]]; then
			if [[ "${#check[@]}" -ge 3 ]]; then
				run_check "${check[@]}" &
				pids+=("$!")	

				if [[ "${#pids[@]}" -ge "$JOBS" ]]; then
					wait_checks "${pids[@]}" || status=1
					pids=()
				fi
			else
				print_error "Unexpected arguments count: got ${#check[@]}, want >=3"
				status=1
			fi

			check=()
		else
			check+=("$1")
		fi

		shift
	done

	if [[ "${#pids[@]}" -gt 0 ]]; then
		wait_checks "${pids[@]}" || status=1
	fi

	return "$status"
}

wait_checks() {
	local status=0

	local pid
	for pid in "$@"; do
		wait "$pid" || status=1
	done

	return "$status"
}

main() {
	local start="$SECONDS"

	print_header "GoVim CI"
	for number in (1, 2, 3, 4); do

}

