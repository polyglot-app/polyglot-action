# Polyglot Action

GitHub Action to install the [Polyglot](https://polyglotstudio.app) Linux CLI from GitHub Releases (with SHA-256 verification) and compile or check ICU MessageFormat v2 (`.mf2`) and Project Fluent (`.ftl`) translations in CI.

## Usage

### Build translations (latest release)

```yaml
- uses: actions/checkout@v4
- uses: polyglot-app/polyglot-action@v1
```

### Pin a specific version & working directory

```yaml
- uses: actions/checkout@v4
- uses: polyglot-app/polyglot-action@v1
  with:
    version: "0.4.0"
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

### Install CLI only (`PATH` & `bin-path` output)

```yaml
- uses: polyglot-app/polyglot-action@v1
  id: polyglot
  with:
    command: none

- run: polyglot --version
```

## Inputs

| Input | Default | Description |
| --- | --- | --- |
| `version` | `latest` | Polyglot release version (`0.4.0`, `v0.4.0`, or `latest`) |
| `working-directory` | `.` | Directory (or newline-separated list of directories) containing `polyglot.toml` |
| `command` | `build` | CLI command to run: `build`, `check`, or `none` (install CLI only) |
| `target` | `""` | Optional target ID filter passed via `--target` |
| `strict` | `false` | Fail if any compiler warning is emitted (`--strict`) |
| `token` | `${{ github.token }}` | GitHub token used when resolving `latest` via the GitHub Releases API |

## Outputs

| Output | Description |
| --- | --- |
| `version` | Resolved Polyglot CLI version (without leading `v`) |
| `bin-path` | Absolute path to the installed `polyglot` binary |

## License

[MIT](LICENSE)
