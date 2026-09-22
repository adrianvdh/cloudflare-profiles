#!/bin/zsh
# cloudflare-profile-hook.sh — directory-based auto-switch for cloudflare-profile.sh.
#
# Source this once at shell start (e.g. from ~/.zshrc):
#
#   source /path/to/cloudflare-profile-hook.sh
#
# It registers a zsh `chpwd` hook that resolves $PWD against the
# `[rule "<dir>"]` sections of ~/.cloudflare/config (longest matching prefix
# wins, falling back to `[core] default`) and re-sources cloudflare-profile.sh
# whenever the resolved profile differs from $CLOUDFLARE_PROFILE.
#
# Tolerates a missing ~/.cloudflare/config entirely (no-op on every cd, no
# error) for anyone who hasn't set this up yet.
#
# Config format:
#
#   [core]
#   default = personal
#
#   [rule "~/Code/work"]
#   profile = work

_cfp_hook_dir="${0:A:h}"

_cloudflare_profile_resolve() {
    local dir="${1:a}"
    local config="${CLOUDFLARE_CONFIG_FILE:-$HOME/.cloudflare/config}"
    [ -f "$config" ] || return 1

    local best_profile="" best_len=0 default_profile=""
    local in_rule="" rule_dir="" in_core=0

    local rule_prefix='[rule "'
    local rule_suffix='"]'

    while IFS= read -r line; do
        if [[ "$line" == "[core]" ]]; then
            in_core=1
            in_rule=""
            continue
        fi
        if [[ "$line" == "$rule_prefix"*"$rule_suffix" ]]; then
            in_core=0
            rule_dir="${line#"$rule_prefix"}"
            rule_dir="${rule_dir%"$rule_suffix"}"
            if [[ "$rule_dir" == "~/"* ]]; then
                rule_dir="$HOME/${rule_dir#\~/}"
            fi
            in_rule="$rule_dir"
            continue
        fi
        if [[ "$line" == *"="* ]]; then
            local key="${line%%=*}" value="${line#*=}"
            key="${key// /}"
            value="${value# }"
            value="${value%% }"
            if [ "$in_core" = "1" ] && [ "$key" = "default" ]; then
                default_profile="$value"
            elif [ -n "$in_rule" ] && [ "$key" = "profile" ]; then
                if [[ "$dir/" == "$in_rule"/* ]]; then
                    if [ "${#in_rule}" -gt "$best_len" ]; then
                        best_profile="$value"
                        best_len="${#in_rule}"
                    fi
                fi
            fi
        fi
    done <"$config"

    if [ -n "$best_profile" ]; then
        echo "$best_profile"
    elif [ -n "$default_profile" ]; then
        echo "$default_profile"
    else
        return 1
    fi
}

_cloudflare_profile_chpwd() {
    local resolved
    resolved="$(_cloudflare_profile_resolve "$PWD")" || return 0
    [ "$resolved" = "${CLOUDFLARE_PROFILE:-}" ] && return 0

    # Clear whatever the PREVIOUS directory's profile exported before
    # attempting the new one - so a rule that names a profile with no
    # credentials (yet) fails into an empty, honest state instead of
    # silently leaving a stale, unrelated account's token active.
    unset CLOUDFLARE_API_TOKEN CLOUDFLARE_ACCOUNT_ID CLOUDFLARE_PROFILE

    [ -f "$_cfp_hook_dir/cloudflare-profile.sh" ] || return 0
    source "$_cfp_hook_dir/cloudflare-profile.sh" "$resolved"
}

autoload -U add-zsh-hook
add-zsh-hook chpwd _cloudflare_profile_chpwd

# Resolve once immediately for the shell's starting directory.
_cloudflare_profile_chpwd
