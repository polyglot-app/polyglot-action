#!/usr/bin/env bash
set -euo pipefail

REPO="${POLYGLOT_RELEASE_REPO:-polyglot-app/polyglot}"
CRATE_NAME="${POLYGLOT_CRATE_NAME:-polyglot-cli}"
OS="$(uname -s)"
ARCH="$(uname -m)"

requested_version="${INPUT_VERSION:-latest}"
requested_version="$(printf '%s' "$requested_version" | tr -d '[:space:]')"

if [[ -z "$requested_version" || "$requested_version" == "latest" ]]; then
    api_url="https://crates.io/api/v1/crates/${CRATE_NAME}"
    crate_json="$(curl -fsSL -H "User-Agent: polyglot-action (https://github.com/polyglot-app/polyglot-action)" "$api_url")"
    if command -v jq >/dev/null 2>&1; then
        version="$(printf '%s\n' "$crate_json" | jq -r '.crate.max_stable_version // .crate.max_version // .crate.newest_version // empty')"
    else
        version="$(printf '%s\n' "$crate_json" | sed -nE 's/.*"max_stable_version"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -n 1)"
        if [[ -z "$version" ]]; then
            version="$(printf '%s\n' "$crate_json" | sed -nE 's/.*"max_version"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -n 1)"
        fi
    fi
    if [[ -z "$version" ]]; then
        echo "::error::Failed to resolve latest ${CRATE_NAME} version from ${api_url}" >&2
        exit 1
    fi
else
    version="${requested_version#v}"
fi

tag="v${version}"
install_dir="${INPUT_INSTALL_DIR:-${RUNNER_TEMP:-/tmp}/polyglot-cli-${version}}"
bin_dir="${install_dir}/bin"
case "$OS" in
    MINGW*|MSYS*|CYGWIN*) bin_name="polyglot.exe" ;;
    *) bin_name="polyglot" ;;
esac
bin_path="${bin_dir}/${bin_name}"
mkdir -p "$bin_dir"

if [[ -x "$bin_path" ]]; then
    echo "Reusing cached Polyglot CLI ${tag} at ${bin_path}."
else
    # Fast path: download prebuilt Linux x86_64 binary from GitHub Releases when available.
    if [[ "$OS" == "Linux" && ( "$ARCH" == "x86_64" || "$ARCH" == "amd64" ) ]]; then
        asset_name="polyglot-cli-${version}-linux-x86_64-ce"
        base_url="https://github.com/${REPO}/releases/download/${tag}"
        tmp_asset="${install_dir}/${asset_name}"
        echo "Checking GitHub Releases for prebuilt ${asset_name} (${tag})..."
        if curl -fsSL "${base_url}/${asset_name}" -o "$tmp_asset" 2>/dev/null; then
            if curl -fsSL "${base_url}/SHA256SUMS.txt" -o "${install_dir}/SHA256SUMS.txt" 2>/dev/null; then
                expected_hash="$(awk -v name="$asset_name" '$2 == name { print $1; exit }' "${install_dir}/SHA256SUMS.txt")"
                if [[ -n "$expected_hash" ]]; then
                    actual_hash="$(sha256sum "$tmp_asset" | awk '{print $1}')"
                    if [[ "$actual_hash" != "$expected_hash" ]]; then
                        echo "::error::SHA-256 mismatch for ${asset_name}: expected ${expected_hash}, got ${actual_hash}" >&2
                        rm -f "$tmp_asset"
                        exit 1
                    fi
                    echo "Verified SHA-256 checksum for ${asset_name}."
                fi
            fi
            mv -f "$tmp_asset" "$bin_path"
            chmod +x "$bin_path"
            echo "Installed prebuilt Polyglot CLI ${tag} from GitHub Releases."
        else
            rm -f "$tmp_asset"
            echo "Prebuilt GitHub Release asset ${asset_name} not available yet; falling back to crates.io."
        fi
    fi

    # Fallback: compile and install from crates.io (cached by actions/cache for subsequent runs).
    if [[ ! -x "$bin_path" ]]; then
        if ! command -v cargo >/dev/null 2>&1; then
            echo "::error::cargo is required to install ${CRATE_NAME} from crates.io but was not found on PATH." >&2
            exit 1
        fi
        echo "Installing ${CRATE_NAME} ${tag} from crates.io..."
        cargo install "$CRATE_NAME" --version "$version" --locked --root "$install_dir"
    fi
fi

if [[ -n "${GITHUB_PATH:-}" ]]; then
    printf '%s\n' "$bin_dir" >> "$GITHUB_PATH"
fi

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf 'version=%s\n' "$version" >> "$GITHUB_OUTPUT"
    printf 'bin-path=%s\n' "$bin_path" >> "$GITHUB_OUTPUT"
fi

"$bin_path" --version

command_name="$(printf '%s' "${INPUT_COMMAND:-build}" | tr -s '[:space:]' ' ' | sed -E 's/^ //; s/ $//')"
case "$command_name" in
    none)
        echo "Skipping CLI execution (command: none)."
        exit 0
        ;;
    build|check)
        ;;
    "archive export")
        output_path="$(printf '%s' "${INPUT_OUTPUT:-}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
        if [[ -z "$output_path" ]]; then
            echo "::error::Input 'output' is required when command is 'archive export'." >&2
            exit 1
        fi

        dirs_raw="${INPUT_WORKING_DIRECTORY:-.}"
        export_dir=""
        dir_count=0
        while IFS= read -r raw_dir || [[ -n "$raw_dir" ]]; do
            dir="$(printf '%s' "$raw_dir" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
            [[ -z "$dir" ]] && continue
            export_dir="$dir"
            dir_count=$((dir_count + 1))
        done <<< "$dirs_raw"

        if [[ "$dir_count" -gt 1 ]]; then
            echo "::error::Command 'archive export' only supports a single working-directory." >&2
            exit 1
        fi
        if [[ "$dir_count" -eq 0 ]]; then
            export_dir="."
        fi

        echo "==> polyglot archive export --config ${export_dir} --output ${output_path}"
        "$bin_path" archive export --config "$export_dir" --output "$output_path"
        exit 0
        ;;
    "archive import")
        archive_path="$(printf '%s' "${INPUT_ARCHIVE:-}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
        output_path="$(printf '%s' "${INPUT_OUTPUT:-}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
        if [[ -z "$archive_path" ]]; then
            echo "::error::Input 'archive' is required when command is 'archive import'." >&2
            exit 1
        fi
        if [[ -z "$output_path" ]]; then
            echo "::error::Input 'output' is required when command is 'archive import'." >&2
            exit 1
        fi

        import_args=(--output "$output_path")
        if [[ "${INPUT_FORCE:-false}" == "true" ]]; then
            import_args+=(--force)
        fi

        echo "==> polyglot archive import ${archive_path} ${import_args[*]}"
        "$bin_path" archive import "$archive_path" "${import_args[@]}"
        exit 0
        ;;
    *)
        echo "::error::Unsupported command '${command_name}'. Expected 'build', 'check', 'archive export', 'archive import', or 'none'." >&2
        exit 1
        ;;
esac

extra_args=()
if [[ -n "${INPUT_TARGET:-}" ]]; then
    extra_args+=(--target "${INPUT_TARGET}")
fi
if [[ "${INPUT_STRICT:-false}" == "true" ]]; then
    extra_args+=(--strict)
fi

dirs_raw="${INPUT_WORKING_DIRECTORY:-.}"
ran=0
while IFS= read -r raw_dir || [[ -n "$raw_dir" ]]; do
    dir="$(printf '%s' "$raw_dir" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    [[ -z "$dir" ]] && continue
    echo "==> polyglot ${command_name} --config ${dir}"
    "$bin_path" "$command_name" --config "$dir" "${extra_args[@]}"
    ran=$((ran + 1))
done <<< "$dirs_raw"

if [[ "$ran" -eq 0 ]]; then
    echo "==> polyglot ${command_name} --config ."
    "$bin_path" "$command_name" --config "." "${extra_args[@]}"
fi
