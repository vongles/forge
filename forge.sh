i#!/bin/bash
#
# --- The Forge: Project Scaffolding Engine ---
# This script generates a project directory from structured definition files.
# It can operate in two modes:
# 1. Bundle Mode: Sources a single .sh file that defines the project.
# 2. TOML Mode: Parses one or more .toml files to build the project.
#

set -eo pipefail

# --- Configuration & Dependencies ---
# yq is used to parse TOML files. It's a lightweight and powerful tool.
# On Arch: sudo pacman -S yq
REQUIRED_TOOL="yq"

# --- Helper Functions ---
function print_usage() {
    echo "The Forge: Project Scaffolding Engine"
    echo "-------------------------------------"
    echo "Usage: forge.sh [MODE] [FILES...]"
    echo ""
    echo "Modes:"
    echo "  --bundle <bundle_file.sh>   Generate a project from a single shell bundle."
    echo "  <file1.toml> [file2.toml...]  Generate a project from one or more TOML files (default)."
    echo ""
    echo "Example (TOML Mode):"
    echo "  ./forge.sh project-config.toml project-database.toml"
    echo ""
    echo "Example (Bundle Mode):"
    echo "  ./forge.sh --bundle project-bundle.sh"
}

function check_deps() {
    if ! command -v "$REQUIRED_TOOL" &> /dev/null; then
        echo "Error: Required tool '$REQUIRED_TOOL' is not installed." >&2
        echo "Please install it to parse .toml files (e.g., 'sudo pacman -S yq')." >&2
        exit 1
    fi
}

function write_project_files() {
    # This function expects a bash associative array named PROJECT_FILES to be in scope.
    if [ ${#PROJECT_FILES[@]} -eq 0 ]; then
        echo "Warning: No files were defined for generation." >&2
        return
    fi

    echo "Forging project in current directory..."
    for path in "${!PROJECT_FILES[@]}"; do
        content="${PROJECT_FILES[$path]}"
        
        # Create parent directories if they don't exist
        mkdir -p "$(dirname "$path")"
        
        echo "  -> Creating file: $path"
        # Use printf to avoid issues with content interpretation
        printf '%s\n' "$content" > "$path"

        # Make shell scripts executable
        if [[ "$path" == *.sh ]]; then
            chmod +x "$path"
        fi
    done
    echo "Project forging complete."
}

# --- Main Logic ---
if [[ $# -eq 0 ]]; then
    print_usage
    exit 1
fi

MODE="toml"
if [[ "$1" == "--bundle" ]]; then
    MODE="bundle"
    shift
fi

# Associative array to hold file paths and their content
declare -gA PROJECT_FILES

if [[ "$MODE" == "bundle" ]]; then
    if [[ ! -f "$1" ]]; then
        echo "Error: Bundle file not found: $1" >&2
        exit 1
    fi
    echo "Loading project from bundle: $1"
    # The bundle script is expected to populate the PROJECT_FILES array
    source "$1"
    write_project_files

elif [[ "$MODE" == "toml" ]]; then
    check_deps
    echo "Loading project from TOML files..."
    for toml_file in "$@"; do
        if [[ ! -f "$toml_file" ]]; then
            echo "Warning: TOML file not found, skipping: $toml_file" >&2
            continue
        fi

        # Use yq to parse the TOML file into a format we can loop through in bash
        # The output will be lines of "path|base64_encoded_content"
        while IFS='|' read -r path content_b64; do
            # Decode the base64 content to handle multi-line and special characters
            content=$(echo "$content_b64" | base64 -d)
            PROJECT_FILES["$path"]="$content"
        done < <(yq -r '.files[] | .path + "|" + .content' "$toml_file" | yq -r '. as $line | ($line | split("|")[0]) + "|" + ($line | split("|")[1:] | join("|") | @base64)')
    done
    write_project_files
fi

exit 0
