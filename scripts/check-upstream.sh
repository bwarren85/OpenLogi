#!/bin/sh
# Reports how far this fork is behind OpenLogi. It only fetches: nothing is
# merged or changed. How to sync is in CLAUDE.md, "Staying in sync with
# upstream".
#
# Run from Terminal: scripts/check-upstream.sh
# With --hook (Claude Code's SessionStart hook) the answer is the JSON the
# hook expects: a line for the user and the same line for Claude.
set -eu

cd "$(dirname "$0")/.."

report() {
    if ! GIT_TERMINAL_PROMPT=0 git fetch --quiet upstream master 2>/dev/null; then
        echo "Upstream check: couldn't reach OpenLogi's GitHub, so this wasn't checked."
        return
    fi
    behind=$(git rev-list --count HEAD..upstream/master)
    if [ "$behind" -eq 0 ]; then
        echo "Upstream check: MXBar is up to date with OpenLogi."
        return
    fi
    # Changes to the crates the bridge or the bundled agent are built from.
    relevant=$(git rev-list --count HEAD..upstream/master -- crates \
        ':!crates/openlogi-desktop' ':!crates/openlogi-overlay' \
        ':!crates/openlogi-ui' ':!crates/openlogi-cli')
    since=$(git log -1 --format=%cs "$(git merge-base HEAD upstream/master)")
    echo "Upstream check: OpenLogi has $behind new commits since $since, $relevant of them in code MXBar uses. Ask Claude to sync when you want them."
}

if [ "${1:-}" = "--hook" ]; then
    report | python3 -I -c 'import json, sys
line = sys.stdin.read().strip()
print(json.dumps({"systemMessage": line, "hookSpecificOutput": {
    "hookEventName": "SessionStart",
    "additionalContext": line + " (Report only: do not sync unless the user asks.)"}}))'
else
    report
fi
