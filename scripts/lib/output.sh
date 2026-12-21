GREEN=$'\033[32m'
RED=$'\033[31m'
YELLOW=$'\033[33m'
CYAN=$'\033[36m'
RESET=$'\033[0m'

print_header() {
	local header="$1"

	printf "======== %s ========\n" "$header"
}

print_stage() {
	local stage_number="$1"
	local stage_count="$2"
	local current_stage="$3"


	printf "[%d/%d] %s\n" "$stage_number" "$stage_count" "$current_stage"
}

print_colored() {
	local fd="$1"
	local color="$2"
	local icon="$3"
	local message="$4"

	if ! supports_color "$fd"; then
		printf "%s %s\n" "$icon" "$message" >&"$fd"
	else
		printf "%s %s%s%s\n" "$icon" "$color" "$message" "$RESET" >&"$fd"
	fi
}

print_success() {
	print_colored 1 "$GREEN" "  ✅" "$1"
}

print_error() {
	print_colored 2 "$RED" "  ❌" "$1"
}

print_warning() {
	print_colored 2 "$YELLOW" "  ⚠️" "$1"
}

print_info() {
	print_colored 1 "$CYAN" "➡" "$1"
}

print_separator() {
	printf "────────────────────\n"
}

supports_color() {
	[[ -t "$1" && -z "${NO_COLOR:-}" ]]
}
