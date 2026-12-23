# Polyglot Action

GitHub Action to install the [Polyglot](https://polyglotstudio.app) CLI (`polyglot-cli`) and compile or check ICU MessageFormat v2 (`.mf2`) and Project Fluent (`.ftl`) translations in CI.

## How Installation Works (Hybrid Fast Path)

1. **Version resolution:** When `version` is `latest` (default), the action queries crates.io for the latest stable `polyglot-cli` version so newly published crate releases are available immediately.
2. **Cache restore:** The action checks `actions/cache@v4` for a cached binary keyed by `polyglot-cli-<os>-<arch>-<version>`.
3. **GitHub Releases fast path (Linux x86_64):** On a cache miss, it first attempts to download the prebuilt `polyglot-cli-<version>-linux-x86_64-ce` binary from GitHub Releases and verifies its SHA-256 checksum against `SHA256SUMS.txt`.
4. **crates.io fallback:** If the GitHub Release asset is not published yet (for example during a new release bootstrap) or on non-Linux-x86_64 runners (macOS, arm64, Windows), it automatically falls back to `cargo install polyglot-cli --version <version> --locked` from crates.io and caches the compiled binary for subsequent runs.

## Usage

### Build translations (latest crates.io release)

```yaml
- uses: actions/checkout@v4
- uses: polyglot-app/polyglot-action@v1
```

### Pin a specific version & working directory

```yaml
- uses: actions/checkout@v4
- uses: polyglot-app/polyglot-action@v1
  with:
    version: "0.8.0"
    working-directory: "website"
```

### Build multiple directories (without a workspace manifest)

```yaml
- uses: actions/checkout@v4
- uses: polyglot-app/polyglot-action@v1
  with:
    working-directory: |
      website
      website/docs
```

### Check translations strictly on pull requests

```yaml
- uses: actions/checkout@v4
- uses: polyglot-app/polyglot-action@v1
  with:
    command: check
    strict: true
```

### Export a source-only archive

```yaml
- uses: actions/checkout@v4
- uses: polyglot-app/polyglot-action@v1
  with:
    command: archive export
    working-directory: "."
    output: dist/polyglot-archive.zip
```

### Import a source-only archive

```yaml
- uses: polyglot-app/polyglot-action@v1
  with:
    command: archive import
    archive: dist/polyglot-archive.zip
    output: extracted-project
    force: true
```

### Install CLI only (`PATH` & `bin-path` output)

```yaml
- uses: actions/checkout@v4
- uses: polyglot-app/polyglot-action@v1
  id: polyglot
  with:
    command: none

- run: polyglot --version
```

## Inputs

| Input | Default | Description |
| --- | --- | --- |
| `version` | `latest` | Polyglot CLI version on crates.io (`0.8.0`, `v0.8.0` or `latest`) |
| `working-directory` | `.` | Directory (or newline-separated list of directories) containing `polyglot.toml` |
| `command` | `build` | CLI command to run: `build`, `check`, `archive export`, `archive import` or `none` (install CLI only) |
| `target` | `""` | Optional target ID filter passed via `--target` |
| `strict` | `false` | Fail if any compiler warning is emitted (`--strict`) |
| `output` | `""` | Output path for `archive export` (destination `.zip` file) or `archive import` (destination directory) |
| `archive` | `""` | Path to the `.zip` archive to import (required for `archive import`) |
| `force` | `false` | Overwrite destination directory if non-empty when running `archive import` (`--force`) |
| `token` | `${{ github.token }}` | Deprecated (kept for backwards compatibility) |

## Outputs

| Output | Description |
| --- | --- |
| `version` | Resolved Polyglot CLI version (without leading `v`) |
| `bin-path` | Absolute path to the installed `polyglot` binary |

## License

[MIT](LICENSE)
