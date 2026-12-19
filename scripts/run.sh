#!/usr/bin/env bash
set -euo pipefail

REPO="${POLYGLOT_RELEASE_REPO:-polyglot-app/polyglot}"
OS="$(uname -s)"
ARCH="$(uname -m)"

if [[ "$OS" != "Linux" || ( "$ARCH" != "x86_64" && "$ARCH" != "amd64" ) ]]; then
    echo "::error::polyglot-action currently supports Linux x86_64 runners (detected ${OS}/${ARCH})." >&2
    exit 1
fi

requested_version="${INPUT_VERSION:-latest}"
requested_version="$(printf '%s' "$requested_version" | tr -d '[:space:]')"

if [[ -z "$requested_version" || "$requested_version" == "latest" ]]; then
    api_url="https://api.github.com/repos/${REPO}/releases/latest"
    curl_headers=(-H "Accept: application/vnd.github+json" -H "User-Agent: polyglot-action")
    if [[ -n "${INPUT_TOKEN:-}" ]]; then
        curl_headers+=(-H "Authorization: Bearer ${INPUT_TOKEN}")
    fi
    release_json="$(curl -fsSL "${curl_headers[@]}" "$api_url")"
    if command -v jq >/dev/null 2>&1; then
        tag="$(printf '%s\n' "$release_json" | jq -r '.tag_name // empty')"
    else
        tag="$(printf '%s\n' "$release_json" | sed -nE 's/.*"tag_name"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -n 1)"
    fi
    if [[ -z "$tag" ]]; then
        echo "::error::Failed to resolve latest release tag from ${api_url}" >&2
        exit 1
    fi
else
    tag="v${requested_version#v}"
fi

version="${tag#v}"
asset_name="polyglot-cli-${version}-linux-x86_64-ce"
base_url="https://github.com/${REPO}/releases/download/${tag}"

install_dir="${RUNNER_TEMP:-/tmp}/polyglot-cli-${version}"
bin_path="${install_dir}/polyglot"
mkdir -p "$install_dir"

if [[ ! -x "$bin_path" ]]; then
    echo "Downloading ${asset_name} (${tag})..."
    curl -fsSL "${base_url}/${asset_name}" -o "${install_dir}/${asset_name}"

    if curl -fsSL "${base_url}/SHA256SUMS.txt" -o "${install_dir}/SHA256SUMS.txt" 2>/dev/null; then
        expected_hash="$(awk -v name="$asset_name" '$2 == name { print $1; exit }' "${install_dir}/SHA256SUMS.txt")"
        if [[ -n "$expected_hash" ]]; then
            actual_hash="$(sha256sum "${install_dir}/${asset_name}" | awk '{print $1}')"
            if [[ "$actual_hash" != "$expected_hash" ]]; then
                echo "::error::SHA-256 mismatch for ${asset_name}: expected ${expected_hash}, got ${actual_hash}" >&2
                rm -f "${install_dir}/${asset_name}"
                exit 1
            fi
            echo "Verified SHA-256 checksum for ${asset_name}."
        fi
    fi

    mv -f "${install_dir}/${asset_name}" "$bin_path"
    chmod +x "$bin_path"
else
    echo "Reusing cached Polyglot CLI ${tag} at ${bin_path}."
fi

if [[ -n "${GITHUB_PATH:-}" ]]; then
    printf '%s\n' "$install_dir" >> "$GITHUB_PATH"
fi

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf 'version=%s\n' "$version" >> "$GITHUB_OUTPUT"
    printf 'bin-path=%s\n' "$bin_path" >> "$GITHUB_OUTPUT"
fi

"$bin_path" --version

command_name="${INPUT_COMMAND:-build}"
case "$command_name" in
    none)
        echo "Skipping CLI execution (command: none)."
        exit 0
        ;;
    build|check)
        ;;
    *)
        echo "::error::Unsupported command '${command_name}'. Expected 'build', 'check', or 'none'." >&2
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
