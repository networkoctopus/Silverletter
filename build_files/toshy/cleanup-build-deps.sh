#!/bin/bash
set -euo pipefail

baseline=/tmp/silverletter-base-packages
test -s "$baseline"
report=/usr/share/silverletter/toshy/removed-build-packages.tsv
mapfile -t candidates < <(yq eval '(.toshy_build_deps + .image_build_deps)[]' /ctx/packages.yml | sort -u)
remove=()
for package in "${candidates[@]}"; do
    if ! grep -Fxq "$package" "$baseline" && rpm -q "$package" >/dev/null 2>&1; then
        remove+=("$package")
    fi
done

# RPM does not know which libraries our pip-installed bindings use. Keep the
# explicit runtime package set, and do not autoremove their dependencies.
mapfile -t runtime_packages < <(yq eval '.toshy_deps[]' /ctx/packages.yml)
rpm -q "${runtime_packages[@]}"
dnf5 -y mark user "${runtime_packages[@]}"
: > "$report"
if (( ${#remove[@]} )); then
    rpm -q --qf '%{NAME}\t%{SIZE}\n' "${remove[@]}" > "$report"
    before=$(mktemp)
    rpm -qa --qf '%{NAME}\n' | sort -u > "$before"
    dnf5 --setopt=clean_requirements_on_remove=False remove -y "${remove[@]}"
    # --no-autoremove alone does not prevent removal of RPMs that require a
    # requested package. Fail if DNF cascaded into any other image component.
    mapfile -t erased < <(comm -23 "$before" <(rpm -qa --qf '%{NAME}\n' | sort -u))
    for package in "${erased[@]}"; do
        if ! grep -Fxq "$package" <<< "$(printf '%s\n' "${remove[@]}")"; then
            echo "Build cleanup unexpectedly removed another package: $package" >&2
            exit 1
        fi
    done
    rm "$before"
    # Refuse a build where DNF also removed a declared runtime package.
    rpm -q "${runtime_packages[@]}"
fi

# No autoremove: the base inventory is an invariant, not a hint to DNF.
comm -23 "$baseline" <(rpm -qa --qf '%{NAME}\n' | sort -u) | \
    grep -Ev '^(htop|nvtop|hwloc-libs)$' > /tmp/silverletter-missing-base || true
if [[ -s /tmp/silverletter-missing-base ]]; then
    echo 'Cleanup removed base packages:' >&2
    cat /tmp/silverletter-missing-base >&2
    exit 1
fi

# Test the resulting image, not just the environment that compiled the wheels.
export PYTHONDONTWRITEBYTECODE=1
/usr/lib/toshy/runtime/bin/python /ctx/toshy/check-runtime.py
/usr/lib/toshy/runtime/bin/xwaykeyz --version
python3 - <<'PY'
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Vte', '3.91')
from gi.repository import Gtk, Vte
print('System Python setup UI imports passed after build dependency cleanup')
PY
