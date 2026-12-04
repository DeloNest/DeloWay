#!/usr/bin/env bash
# DeloWay pre-commit checks. Run by hand or through .git/hooks/pre-commit
# (install with: scripts/preflight.sh --install-hook).
#
#   1. Monochrome theme compliance (check-theme.py)
#   2. Python scripts compile, unit tests in tests/ pass
#   3. Bash scripts parse (bash -n), plus shellcheck when it is installed
#   4. Code patterns that caused real bugs: hardcoded home paths, fixed /tmp files,
#      strings concatenated into `sh -c`, hyprctl commands sent as dispatchers
set -uo pipefail
cd "$(dirname "$0")/.."

if [[ "${1:-}" == "--install-hook" ]]; then
    printf '#!/bin/sh\nexec "$(git rev-parse --show-toplevel)/scripts/preflight.sh"\n' > .git/hooks/pre-commit
    chmod +x .git/hooks/pre-commit
    echo "pre-commit hook installed"
    exit 0
fi

fail=0
step() { printf '\n== %s\n' "$1"; }
bad()  { printf '  ✘ %s\n' "$1"; fail=1; }

step "Theme"
./scripts/check-theme.sh >/dev/null 2>&1 && echo "  ✔ monochrome" || bad "check-theme.sh failed (run it for details)"

step "Python"
for f in scripts/*.py; do
    python3 -m py_compile "$f" 2>/dev/null || bad "$f does not compile"
done
[[ $fail -eq 0 ]] && echo "  ✔ compiles"

step "Tests"
python3 -m unittest discover -s tests -q >/dev/null 2>&1 && echo "  ✔ unit tests" || bad "unit tests failed (python3 -m unittest discover -s tests)"

step "Bash"
for f in install.sh update.sh scripts/*.sh bin/*; do
    [[ -f "$f" ]] && head -1 "$f" | grep -q bash || continue
    bash -n "$f" 2>/dev/null || bad "$f has a syntax error"
done
if command -v shellcheck >/dev/null; then
    shellcheck -S error install.sh update.sh scripts/*.sh >/dev/null || bad "shellcheck reported errors"
fi
echo "  ✔ parses"

step "Patterns"
qml=(--include=*.qml)
hits=$(grep -rn "/home/waleed" shell scripts "${qml[@]}" --include=*.py --include=*.sh | grep -v "test-spotify-bridge.py\|preflight.sh")
[[ -n "$hits" ]] && bad "hardcoded home path:"$'\n'"$hits"
hits=$(grep -rn '"/tmp/' shell "${qml[@]}")
[[ -n "$hits" ]] && bad "fixed /tmp file (use ConfigManager.runtimeDir):"$'\n'"$hits"
# A value glued into the script string of sh -c / bash -c. Pass it as "$1" instead.
hits=$(grep -rnE '"(ba)?sh", *"-c", *("[^"]*"|'"'"'[^'"'"']*'"'"') *\+' shell "${qml[@]}" \
       | grep -v "replace(/'/g")
[[ -n "$hits" ]] && bad "string concatenated into sh -c:"$'\n'"$hits"
hits=$(grep -rnE 'dispatch\("(switchxkblayout|keyword|reload|setcursor)' shell "${qml[@]}")
[[ -n "$hits" ]] && bad "hyprctl command sent as a dispatcher (use execDetached hyprctl):"$'\n'"$hits"
# Hyprland 0.57 is Lua-only: classic dispatchers/keywords go through Hypr.dispatch (QML)
# or scripts/deloway_hypr.py, which translate for whichever Hyprland is running.
hits=$(grep -rn 'Hyprland\.dispatch(' shell "${qml[@]}" | grep -v 'services/Hypr.qml')
[[ -n "$hits" ]] && bad "Hyprland.dispatch() with classic syntax (use Hypr.dispatch):"$'\n'"$hits"
hits=$(grep -rnE '"hyprctl", *("-i", *[^,]+, *)?"(keyword|dispatch|--batch)"|hyprctl +(keyword|dispatch|--batch) ' scripts bin --include=*.py --include=*.sh \
       | grep -v 'deloway_hypr.py\|preflight.sh\|^\S*: *#')
[[ -n "$hits" ]] && bad "hyprctl keyword/dispatch in a helper (use scripts/deloway_hypr.py):"$'\n'"$hits"
# Theme-dependent colour picked inside a component: belongs in Theme.qml as a token.
hits=$(grep -rnE 'Theme\.(isGlass|isDark|isLight) \?[^:]*Qt\.rgba|Theme\.(isGlass|isDark|isLight) \?[^:]*:[^,;]*Qt\.rgba' shell/components "${qml[@]}")
[[ -n "$hits" ]] && bad "theme-dependent colour in a component (add a token to Theme.qml):"$'\n'"$hits"
[[ $fail -eq 0 ]] && echo "  ✔ clean"

echo
if [[ $fail -ne 0 ]]; then echo "preflight FAILED"; exit 1; fi
echo "preflight passed"
