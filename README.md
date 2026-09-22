# cloudflare-profiles

AWS-CLI-style named-profile switching for Cloudflare API tokens, the way `AWS_PROFILE` does it for AWS. Wrangler itself has no equivalent — its native "auth profiles" are OAuth-only and directory-bound. This is a small, dependency-free, secret-free tool: it never stores or transmits a credential itself, it only resolves one out of a local ini file into your shell's environment.

## Files

- `cloudflare-profile.sh` — sourceable exporter. Resolves a named profile out of `~/.cloudflare/credentials` into `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_PROFILE`.
- `cloudflare-profile-hook.sh` — sourced once at shell start. Registers a zsh `chpwd` hook that resolves the current directory against `~/.cloudflare/config` and auto-sources `cloudflare-profile.sh` on `cd`.
- `bin/cloudflare-profiles` — read-only helper: `list` (profile names) and `current` (`$CLOUDFLARE_PROFILE`).

## `cloudflare-profile.sh` must be sourced, not executed

Running it as `./cloudflare-profile.sh` starts a subprocess that cannot mutate your shell's environment — the exported variables would vanish the moment the subprocess exits. Always:

```zsh
source /path/to/cloudflare-profile.sh <profile-name>
```

## `~/.cloudflare/credentials` (ini, same shape as `~/.aws/credentials`)

```ini
[work]
cloudflare_api_token = <placeholder>
cloudflare_account_id = <placeholder>

[personal]
cloudflare_api_token = <placeholder>
cloudflare_account_id = <placeholder>
```

This file holds real secrets — this repo never ships or generates one. Keep it out of version control, or encrypt it at rest (e.g. with [SOPS](https://github.com/getsops/sops)) if it lives in a dotfiles repo.

## `~/.cloudflare/config` (plain, no secrets, safe to commit)

```ini
[core]
default = personal

[rule "~/Code/work"]
profile = work
```

`cloudflare-profile-hook.sh` walks the `[rule "<dir>"]` sections and picks the one whose directory is the longest matching prefix of `$PWD`, falling back to `[core] default`. A directory with no matching rule and no default is a silent no-op — it never errors on every `cd`.

## Setup

```zsh
# ~/.zshrc (or wherever you source shell startup files)
source /path/to/cloudflare-profile-hook.sh
```

## Precedence vs Wrangler's native auth profiles

Cloudflare's own documentation states that the `CLOUDFLARE_API_TOKEN` environment variable always overrides Wrangler's native (OAuth-based, directory-bound) auth profiles. Because this tool works purely by exporting that env var, it never conflicts with or fights Wrangler's own profile mechanism — the two coexist safely.

## Testing

```zsh
./test/smoke.sh
```

Fixture-based, no framework: asserts the exporter resolves a known profile and errors cleanly on an unknown one, and that the hook's resolver picks the longest-prefix rule among overlapping fixture paths.

## License

MIT
