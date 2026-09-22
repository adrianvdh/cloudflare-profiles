#!/bin/zsh
# cloudflare-profile.sh — AWS-CLI-style named profile resolver for Cloudflare.
#
# Must be SOURCED, not executed: a script run as a subprocess cannot mutate
# its parent shell's environment, and this script exists to export env vars
# into the calling shell.
#
#   source cloudflare-profile.sh <profile-name>
#
# Exports CLOUDFLARE_API_TOKEN, CLOUDFLARE_ACCOUNT_ID, CLOUDFLARE_PROFILE from
# a `[profile-name]` section of ~/.cloudflare/credentials (ini format, same
# shape as ~/.aws/credentials):
#
#   [work]
#   cloudflare_api_token = xxx
#   cloudflare_account_id = xxx
#
# Never `exit`s (would kill the caller's interactive shell) — only `return`.

# $ZSH_EVAL_CONTEXT only exists in zsh, and is only reliable for detecting
# direct-execution-vs-sourced THERE. Also intended to be sourced from a bash
# caller (e.g. hstack's claude-workspace.sh) - skip the check entirely in
# that case rather than risk a false positive that calls `exit` and kills
# the caller's shell.
if [ -n "$ZSH_VERSION" ]; then
    case "$ZSH_EVAL_CONTEXT" in
        *:file) ;; # sourced - continue
        *)
            echo "cloudflare-profile.sh must be sourced, not executed: source $0 <profile-name>" >&2
            exit 1
            ;;
    esac
fi

if [ $# -eq 0 ]; then
    echo "Usage: source cloudflare-profile.sh <profile-name>" >&2
    return 1
fi

_cfp_name="$1"
_cfp_credentials_file="${CLOUDFLARE_CREDENTIALS_FILE:-$HOME/.cloudflare/credentials}"

if [ ! -f "$_cfp_credentials_file" ]; then
    echo "cloudflare-profile: credentials file not found at $_cfp_credentials_file" >&2
    unset _cfp_name _cfp_credentials_file
    return 1
fi

_cfp_creds=$(awk -v profile="[$_cfp_name]" '
BEGIN { found = 0 }
$0 == profile { found = 1; next }
found && /^\[/ && $0 != profile { found = 0 }
found && /^cloudflare_api_token/ {
    gsub(/^cloudflare_api_token[[:space:]]*=[[:space:]]*/, "")
    token = $0
}
found && /^cloudflare_account_id/ {
    gsub(/^cloudflare_account_id[[:space:]]*=[[:space:]]*/, "")
    account = $0
}
END {
    if (token) {
        print token "|" account
    }
}' "$_cfp_credentials_file")

if [ -z "$_cfp_creds" ]; then
    echo "cloudflare-profile: profile [$_cfp_name] not found (or has no cloudflare_api_token) in $_cfp_credentials_file" >&2
    unset _cfp_name _cfp_credentials_file _cfp_creds
    return 1
fi

export CLOUDFLARE_API_TOKEN="${_cfp_creds%%|*}"
export CLOUDFLARE_ACCOUNT_ID="${_cfp_creds#*|}"
export CLOUDFLARE_PROFILE="$_cfp_name"

unset _cfp_name _cfp_credentials_file _cfp_creds
