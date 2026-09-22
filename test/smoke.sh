#!/bin/zsh
# test/smoke.sh — fixture-based smoke test, no framework required.
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
ROOT_DIR="${SCRIPT_DIR:h}"
FAIL=0

pass() { echo "ok - $1"; }
fail() {
    echo "not ok - $1" >&2
    FAIL=1
}

# --- cloudflare-profile.sh: known profile resolves ---
export CLOUDFLARE_CREDENTIALS_FILE="$SCRIPT_DIR/fixtures/credentials"
unset CLOUDFLARE_API_TOKEN CLOUDFLARE_ACCOUNT_ID CLOUDFLARE_PROFILE 2>/dev/null || true
source "$ROOT_DIR/cloudflare-profile.sh" test

if [ "$CLOUDFLARE_API_TOKEN" = "dummy-test-token-0001" ]; then
    pass "cloudflare-profile.sh exports the fixture token for [test]"
else
    fail "cloudflare-profile.sh did not export the expected token (got: $CLOUDFLARE_API_TOKEN)"
fi

if [ "$CLOUDFLARE_ACCOUNT_ID" = "dummy-account-0001" ]; then
    pass "cloudflare-profile.sh exports the fixture account id for [test]"
else
    fail "cloudflare-profile.sh did not export the expected account id (got: $CLOUDFLARE_ACCOUNT_ID)"
fi

if [ "$CLOUDFLARE_PROFILE" = "test" ]; then
    pass "cloudflare-profile.sh exports CLOUDFLARE_PROFILE"
else
    fail "cloudflare-profile.sh did not export CLOUDFLARE_PROFILE (got: $CLOUDFLARE_PROFILE)"
fi

# --- cloudflare-profile.sh: unknown profile errors cleanly, does not crash the shell ---
unset CLOUDFLARE_API_TOKEN CLOUDFLARE_ACCOUNT_ID CLOUDFLARE_PROFILE
if source "$ROOT_DIR/cloudflare-profile.sh" does-not-exist 2>/tmp/cfp-smoke-err; then
    fail "cloudflare-profile.sh should have returned non-zero for an unknown profile"
else
    pass "cloudflare-profile.sh returns non-zero for an unknown profile"
fi
if grep -q "not found" /tmp/cfp-smoke-err; then
    pass "cloudflare-profile.sh prints a clear error to stderr for an unknown profile"
else
    fail "cloudflare-profile.sh did not print the expected error"
fi
rm -f /tmp/cfp-smoke-err

# --- cloudflare-profile-hook.sh resolver: longest-prefix match ---
export CLOUDFLARE_CONFIG_FILE="$SCRIPT_DIR/fixtures/config"
mkdir -p /tmp/cfp-fixture/project/nested
source "$ROOT_DIR/cloudflare-profile-hook.sh" >/dev/null 2>&1 || true

resolved_parent="$(_cloudflare_profile_resolve /tmp/cfp-fixture/project)"
if [ "$resolved_parent" = "other" ]; then
    pass "resolver picks the parent-dir rule for /tmp/cfp-fixture/project"
else
    fail "resolver expected 'other' for the parent dir, got '$resolved_parent'"
fi

resolved_nested="$(_cloudflare_profile_resolve /tmp/cfp-fixture/project/nested)"
if [ "$resolved_nested" = "test" ]; then
    pass "resolver picks the longer, more specific rule for the nested dir"
else
    fail "resolver expected 'test' for the nested dir, got '$resolved_nested'"
fi

resolved_default="$(_cloudflare_profile_resolve /tmp/cfp-fixture)"
if [ "$resolved_default" = "other" ]; then
    pass "resolver falls back to [core] default when no rule matches"
else
    fail "resolver expected fallback to 'other', got '$resolved_default'"
fi

rm -rf /tmp/cfp-fixture

# --- cloudflare-profile-hook.sh resolver: missing config is a silent no-op ---
export CLOUDFLARE_CONFIG_FILE="/tmp/cfp-smoke-no-such-config-$$"
if _cloudflare_profile_resolve /tmp >/dev/null 2>/tmp/cfp-smoke-err2; then
    fail "resolver should return non-zero (not error noisily) when config is missing"
else
    pass "resolver returns non-zero silently when ~/.cloudflare/config is missing"
fi
if [ -s /tmp/cfp-smoke-err2 ]; then
    fail "resolver printed output to stderr on a missing config (should be silent)"
else
    pass "resolver is silent on a missing config"
fi
rm -f /tmp/cfp-smoke-err2

# --- cloudflare-profile-hook.sh chpwd: a rule naming a profile with no
# credentials clears the PREVIOUS directory's token instead of leaving it
# stale (a resolvable-but-uncredentialed profile must never look like the
# last real account is still active) ---
export CLOUDFLARE_CONFIG_FILE="$SCRIPT_DIR/fixtures/config"
export CLOUDFLARE_CREDENTIALS_FILE="$SCRIPT_DIR/fixtures/credentials"
mkdir -p /tmp/cfp-fixture/ghost
unset CLOUDFLARE_API_TOKEN CLOUDFLARE_ACCOUNT_ID CLOUDFLARE_PROFILE
source "$ROOT_DIR/cloudflare-profile.sh" test
if [ "$CLOUDFLARE_PROFILE" = "test" ] && [ -n "$CLOUDFLARE_API_TOKEN" ]; then
    pass "precondition: a real profile's token is active before the chpwd test"
else
    fail "precondition failed: expected profile 'test' with a token set"
fi
cd /tmp/cfp-fixture/ghost 2>/dev/null || true
_cloudflare_profile_chpwd 2>/dev/null || true
if [ -z "${CLOUDFLARE_API_TOKEN:-}" ] && [ -z "${CLOUDFLARE_PROFILE:-}" ]; then
    pass "chpwd clears the previous profile's token when the new one has no credentials"
else
    fail "chpwd left a stale token/profile active (TOKEN_set=$([ -n "${CLOUDFLARE_API_TOKEN:-}" ] && echo yes || echo no) PROFILE=${CLOUDFLARE_PROFILE:-})"
fi
cd - >/dev/null
rm -rf /tmp/cfp-fixture

# --- bin/cloudflare-profiles list ---
export CLOUDFLARE_CREDENTIALS_FILE="$SCRIPT_DIR/fixtures/credentials"
listed="$("$ROOT_DIR/bin/cloudflare-profiles" list)"
if [ "$listed" = $'test\nother' ]; then
    pass "bin/cloudflare-profiles list prints fixture profile names"
else
    fail "bin/cloudflare-profiles list expected 'test\\nother', got: $listed"
fi

if [ "$FAIL" = "0" ]; then
    echo "all smoke tests passed"
    exit 0
else
    echo "smoke tests failed" >&2
    exit 1
fi
