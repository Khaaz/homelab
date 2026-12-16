#!/bin/sh

## Prerequesites
get_script_dir() {
	# Get the directory of the currently running script
	local script_dir=$(dirname "$(realpath "$0")")
	echo "$script_dir"
}
SCRIPT_DIR=$(get_script_dir)

## Import
# Import the OS detection function
. $SCRIPT_DIR/is_command_installed.sh

# Import the OS detection function
. $SCRIPT_DIR/get_os.sh

#
## Core
#
# Install the appropriate packages: (sqlite, gettext)
install_dependencies() {
	# Accept a space-separated list of dependencies
	local dependencies="$@"
	local missing_dependencies=""

	# Get the OS ID
	local OS=$(get_os)

	# Check if each dependency is installed
	for dep in $dependencies; do
		local bin_name="$dep"
		local pkg_name="$dep"

		case "$dep" in
			sqlite|sqlite3)
				bin_name="sqlite3"
				if [ "$OS" = "debian" ] || [ "$OS" = "ubuntu" ]; then
					pkg_name="sqlite3"
				else
					pkg_name="sqlite"
				fi
				;;
			gettext)
				bin_name="envsubst"
				;;
			ca-certificates)
				bin_name="update-ca-certificates"
				;;
		esac

		if ! is_command_installed "$bin_name"; then
			missing_dependencies="$missing_dependencies $pkg_name"
		fi
	done

	if [ -z "$missing_dependencies" ]; then
		echo "All dependencies ($dependencies) are already installed."
		return
	fi

	case "$OS" in
		alpine)
			echo "Detected Alpine Linux. Installing $missing_dependencies..."
			apk add --no-cache $missing_dependencies
			;;
		debian|ubuntu)
			echo "Detected $OS. Installing $missing_dependencies..."
			apt-get update && apt-get install -y $missing_dependencies
			;;
		*)
			echo "Unsupported OS: $OS"
			exit 1
			;;
	esac
}

install_dependencies "$@"
