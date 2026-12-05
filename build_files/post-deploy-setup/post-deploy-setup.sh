#!/bin/bash
# Install the per-user components selected by the image setup launcher.
# Toshy's interactive output is shown in a terminal and recorded in LOG_FILE.

set -uo pipefail

INSTALL_TOSHY=false
INSTALL_DESKTOP_THEME=false
INSTALL_FIREFOX=false
INSTALL_APPS=false
REPLACE_FLATPAKS=false
REMOVE_TOSHY=false
REMOVE_FIREFOX=false
REVERT_DESKTOP_THEME=false
TOSHY_INSTALLED_NOW=false

# Running without arguments retains the original install-everything behavior.
if (( $# == 0 )); then
    INSTALL_TOSHY=true
    INSTALL_DESKTOP_THEME=true
    INSTALL_FIREFOX=true
    INSTALL_APPS=true
    REPLACE_FLATPAKS=true
else
    while (( $# )); do
        case "$1" in
            --toshy) INSTALL_TOSHY=true ;;
            --desktop-theme) INSTALL_DESKTOP_THEME=true ;;
            --firefox) INSTALL_FIREFOX=true ;;
            --apps) INSTALL_APPS=true ;;
            --replace-flatpaks) REPLACE_FLATPAKS=true ;;
            --remove-toshy) REMOVE_TOSHY=true ;;
            --remove-firefox) REMOVE_FIREFOX=true ;;
            --revert-desktop-theme) REVERT_DESKTOP_THEME=true ;;
            *) printf 'Unknown setup option: %s\n' "$1" >&2; exit 2 ;;
        esac
        shift
    done
fi

STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/silverletter"
DONE_FILE="$STATE_DIR/initial-setup-done"
SUCCESS_FILE="$STATE_DIR/last-run-success"
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/silverletter"
LOG_FILE="$LOG_DIR/initial-setup.log"
FIREFOX_SENTINEL="${XDG_CONFIG_HOME:-$HOME/.config}/mactahoe/.firefox-done"
FIREFOX_REPO="/usr/share/MacTahoe-gtk-theme"
TOSHY_CONFIG="$HOME/.config/toshy/toshy_config.py"

FLATPAKS=()
if [[ "$INSTALL_APPS" == true ]]; then
    FLATPAKS_FILE="${SILVERLETTER_FLATPAKS_FILE:-/usr/share/silverletter/default-flatpaks.txt}"
    if [[ ! -r "$FLATPAKS_FILE" ]]; then
        FLATPAKS_FILE="$(dirname "${BASH_SOURCE[0]}")/default-flatpaks.txt"
    fi
    if [[ ! -s "$FLATPAKS_FILE" ]]; then
        printf 'Default Flatpak list is missing or empty: %s\n' "$FLATPAKS_FILE" >&2
        exit 1
    fi
    mapfile -t FLATPAKS < "$FLATPAKS_FILE"
fi

mkdir -p "$STATE_DIR" "$LOG_DIR"
rm -f "$SUCCESS_FILE"
: > "$LOG_FILE"
chmod 600 "$LOG_FILE"

progress() {
    printf '\n[%s%%] %s\n' "$1" "$2"
}

wait_to_close() {
    [[ "${SILVERLETTER_EMBEDDED:-0}" == 1 ]] && return
    printf '\n'
    read -r -p "Press Enter to close this window… " || true
}

fail() {
    printf 'ERROR: %s\n' "$1" >> "$LOG_FILE"
    progress 100 "$1"
    wait_to_close
    exit 1
}

firefox_is_running() {
    pgrep -u "$UID" -x firefox >/dev/null 2>&1 || \
        pgrep -u "$UID" -x firefox-bin >/dev/null 2>&1
}

firefox_profile_roots() {
    printf '%s\n' \
        "$HOME/.mozilla/firefox" \
        "${XDG_CONFIG_HOME:-$HOME/.config}/mozilla/firefox" \
        "$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox"
}

firefox_profile_dirs() {
    local root ini profile

    while IFS= read -r root; do
        ini="$root/profiles.ini"
        [[ -s "$ini" ]] || continue

        while IFS= read -r profile; do
            [[ -n "$profile" ]] || continue
            [[ "$profile" == /* ]] || profile="$root/$profile"
            [[ -d "$profile" ]] && printf '%s\n' "$profile"
        done < <(
            awk -F= '
                { sub(/\r$/, "") }
                /^\[Profile[0-9]+\]$/ { in_profile = 1; next }
                /^\[/ { in_profile = 0 }
                in_profile && $1 == "Path" {
                    sub(/^[^=]*=/, "")
                    sub(/\r$/, "")
                    print
                }
            ' "$ini"
        )
    done < <(firefox_profile_roots)
}

firefox_profile_initialized() {
    [[ -n "$(firefox_profile_dirs)" ]]
}

firefox_theme_dir() {
    local root candidate

    while IFS= read -r root; do
        for candidate in \
            "$root/firefox-themes" \
            "$root/.mozilla/firefox/firefox-themes"; do
            if [[ -s "$candidate/userChrome.css" && \
                -s "$candidate/userContent.css" ]]; then
                printf '%s\n' "$candidate"
                return 0
            fi
        done
    done < <(firefox_profile_roots)

    return 1
}

connect_firefox_theme_to_profiles() {
    local source_theme theme_dir profile profile_root root chrome user_js
    local profiles=()

    source_theme=$(firefox_theme_dir) || return 1
    mapfile -t profiles < <(firefox_profile_dirs | sort -u)
    (( ${#profiles[@]} )) || return 1

    for profile in "${profiles[@]}"; do
        profile_root=""
        while IFS= read -r root; do
            if [[ "$profile" == "$root/"* ]]; then
                profile_root="$root"
                break
            fi
        done < <(firefox_profile_roots)
        [[ -n "$profile_root" ]] || profile_root=$(dirname "$profile")

        # Keep the linked theme inside the same Firefox data root. In
        # particular, a Flatpak Firefox cannot follow a link into ~/.mozilla.
        theme_dir="$profile_root/firefox-themes"
        if [[ "$(readlink -f "$source_theme")" != \
            "$(readlink -f "$theme_dir" 2>/dev/null)" ]]; then
            mkdir -p "$theme_dir" || return 1
            cp -a "$source_theme/." "$theme_dir/" || return 1
        fi

        chrome="$profile/chrome"
        if [[ ! -L "$chrome" || \
            "$(readlink -f "$chrome" 2>/dev/null)" != "$(readlink -f "$theme_dir")" ]]; then
            if [[ -e "$chrome" || -L "$chrome" ]]; then
                if [[ ! -e "${chrome}.bak" && ! -L "${chrome}.bak" ]]; then
                    mv "$chrome" "${chrome}.bak" || return 1
                else
                    rm -rf "$chrome" || return 1
                fi
            fi
            ln -s "$theme_dir" "$chrome" || return 1
        fi

        user_js="$profile/user.js"
        touch "$user_js" || return 1
        if grep -q 'user_pref("toolkit\.legacyUserProfileCustomizations\.stylesheets"' \
            "$user_js"; then
            sed -i \
                '/user_pref("toolkit\.legacyUserProfileCustomizations\.stylesheets"/c\user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);' \
                "$user_js" || return 1
        else
            printf '%s\n' \
                'user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);' \
                >> "$user_js" || return 1
        fi
    done
}

firefox_styling_applied() {
    local profile found=false

    while IFS= read -r profile; do
        found=true
        [[ -s "$profile/chrome/userChrome.css" ]] || return 1
        grep -q \
            'user_pref("toolkit\.legacyUserProfileCustomizations\.stylesheets", true);' \
            "$profile/user.js" || return 1
    done < <(firefox_profile_dirs | sort -u)

    [[ "$found" == true ]]
}

toshy_is_installed() {
    [[ -x "$HOME/.local/bin/toshy-services-status" ]] || \
        [[ -f "$HOME/.config/systemd/user/toshy-config.service" ]] || \
        [[ -f "$HOME/.config/systemd/user/toshy-session-monitor.service" ]]
}

confirm_firefox_closed() {
    printf '\nClose every Firefox window, then press Enter to continue.\n'
    read -r -p "Firefox is closed: press Enter… " || true

    if firefox_is_running; then
        progress 58 "Stopping lingering Firefox processes…"
        pkill -TERM -u "$UID" -x firefox 2>/dev/null || true
        pkill -TERM -u "$UID" -x firefox-bin 2>/dev/null || true

        for _ in {1..10}; do
            firefox_is_running || break
            sleep 1
        done

        if firefox_is_running; then
            pkill -KILL -u "$UID" -x firefox 2>/dev/null || true
            pkill -KILL -u "$UID" -x firefox-bin 2>/dev/null || true
        fi
    fi

    firefox_is_running && fail "Firefox could not be stopped."
}

if [[ "$INSTALL_TOSHY" == true ]] && ! toshy_is_installed; then
    progress 5 "Checking internet access for Toshy…"
    if ! curl --connect-timeout 8 --max-time 15 --silent --show-error --fail \
        --head https://github.com/ >> "$LOG_FILE" 2>&1; then
        fail "No internet connection. Setup will be offered again next login."
    fi
fi

if [[ "$REMOVE_TOSHY" == true ]]; then
    if toshy_is_installed; then
        progress 15 "Downloading the Toshy uninstaller…"
        TOSHY_REMOVE_TMP=$(mktemp -d)
        if ! git clone --quiet --depth=1 https://github.com/RedBearAK/Toshy.git \
            "$TOSHY_REMOVE_TMP/Toshy" >> "$LOG_FILE" 2>&1; then
            rm -rf "$TOSHY_REMOVE_TMP"
            fail "The Toshy uninstaller could not be downloaded."
        fi

        progress 35 "Removing Toshy keyboard remapping…"
        cd "$TOSHY_REMOVE_TMP/Toshy" || fail "Could not open the Toshy uninstaller."
        script --quiet --return --flush --append \
            --command 'python3 ./setup_toshy.py uninstall' "$LOG_FILE"
        TOSHY_REMOVE_STATUS=$?
        cd "$HOME" || true
        rm -rf "$TOSHY_REMOVE_TMP"
        [[ $TOSHY_REMOVE_STATUS -eq 0 ]] || \
            fail "Toshy could not be removed. Review the output above."
        toshy_is_installed && \
            fail "Toshy's uninstaller finished, but installed components remain."
    else
        progress 35 "Toshy is not installed for this user."
    fi
fi

if [[ "$INSTALL_TOSHY" == true ]] && ! toshy_is_installed; then
    progress 15 "Downloading Toshy…"
    TOSHY_TMP=$(mktemp -d)
    trap 'rm -rf "$TOSHY_TMP"' EXIT

    if ! git clone --quiet --depth=1 https://github.com/RedBearAK/Toshy.git \
        "$TOSHY_TMP/toshy" >> "$LOG_FILE" 2>&1; then
        fail "Toshy could not be downloaded. Setup will retry next login."
    fi

    progress 35 "Installing Toshy keyboard shortcuts…"
    cd "$TOSHY_TMP/toshy" || fail "Could not open the Toshy installer directory."

    # Preserve a terminal for sudo and Toshy's interactive questions while
    # saving output. Record output only, so hidden password input is not logged.
    # --return propagates the installer's exit status to the setup utility.
    SESSION_TYPE=wayland script --quiet --return --flush --append \
        --command 'python3 ./setup_toshy.py install --override-distro silverblue --skip-native' \
        "$LOG_FILE"
    TOSHY_STATUS=$?
    [[ $TOSHY_STATUS -eq 0 ]] || \
        fail "Toshy installation failed. Review the output above."
    toshy_is_installed || \
        fail "Toshy's installer finished without creating its commands or services."
    TOSHY_INSTALLED_NOW=true
elif [[ "$INSTALL_TOSHY" == true ]]; then
    progress 45 "Toshy is already installed."
fi

if [[ "$TOSHY_INSTALLED_NOW" == true ]]; then
    progress 50 "Setting Toshy's touchpad suspend timeout…"
    if ! grep -Eq '^[[:space:]]*suspend[[:space:]]*=' "$TOSHY_CONFIG"; then
        fail "Toshy's suspend timeout setting could not be found."
    fi
    TOSHY_CONFIG_TMP=$(mktemp "${TOSHY_CONFIG}.XXXXXX")
    if ! sed -E \
        '/^[[:space:]]*suspend[[:space:]]*=/ s/=[[:space:]]*[^,]+,/= 0.1,/' \
        "$TOSHY_CONFIG" > "$TOSHY_CONFIG_TMP"; then
        rm -f "$TOSHY_CONFIG_TMP"
        fail "Toshy's suspend timeout could not be updated."
    fi
    mv "$TOSHY_CONFIG_TMP" "$TOSHY_CONFIG"
    grep -Eq '^[[:space:]]*suspend[[:space:]]*=[[:space:]]*0\.1[[:space:]]*,' \
        "$TOSHY_CONFIG" || fail "Toshy's suspend timeout could not be set to 0.1 seconds."

    if command -v toshy-services-restart >/dev/null 2>&1; then
        toshy-services-restart >> "$LOG_FILE" 2>&1 || \
            fail "Toshy was configured, but its services could not be restarted."
    elif [[ -x "$HOME/.local/bin/toshy-services-restart" ]]; then
        "$HOME/.local/bin/toshy-services-restart" >> "$LOG_FILE" 2>&1 || \
            fail "Toshy was configured, but its services could not be restarted."
    fi
fi

if [[ "$INSTALL_DESKTOP_THEME" == true ]]; then
    progress 53 "Applying the WhiteSur and MacTahoe desktop theme…"

    gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || \
        fail "GNOME dark style could not be enabled."
    gsettings set org.gnome.desktop.interface gtk-theme 'WhiteSur-Dark' || \
        fail "The WhiteSur GTK theme could not be applied."
    gsettings set org.gnome.desktop.interface icon-theme 'MacTahoe' || \
        fail "The MacTahoe icon theme could not be applied."
    gsettings set org.gnome.desktop.interface cursor-theme 'MacTahoe' || \
        fail "The MacTahoe cursor theme could not be applied."
    gsettings set org.gnome.desktop.wm.preferences button-layout \
        'appmenu:minimize,maximize,close' || \
        fail "The minimise and maximise window buttons could not be enabled."
    gsettings set org.gnome.shell.extensions.user-theme name 'WhiteSur-Dark' || \
        fail "The WhiteSur Shell theme could not be applied."
fi

if [[ "$REVERT_DESKTOP_THEME" == true ]]; then
    progress 53 "Restoring the default Adwaita desktop appearance…"
    gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || \
        fail "GNOME dark style could not be restored."
    gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita-dark' || \
        fail "The Adwaita GTK theme could not be restored."
    gsettings set org.gnome.desktop.interface icon-theme 'Adwaita' || \
        fail "The Adwaita icon theme could not be restored."
    gsettings set org.gnome.desktop.interface cursor-theme 'Adwaita' || \
        fail "The Adwaita cursor theme could not be restored."
    gsettings set org.gnome.shell.extensions.user-theme name '' || \
        fail "The default GNOME Shell theme could not be restored."
fi

if [[ "$INSTALL_FIREFOX" == true ]] && \
    { [[ ! -f "$FIREFOX_SENTINEL" ]] || ! firefox_styling_applied; }; then
    progress 55 "Preparing Firefox for MacTahoe styling…"

    if firefox_is_running; then
        confirm_firefox_closed
    fi

    if ! firefox_profile_initialized; then
        printf '\nFirefox needs to open once to create its profile.\n'
        printf 'When the Firefox window appears, wait for it to load and then close it.\n\n'
        MOZ_ENABLE_WAYLAND=1 firefox >> "$LOG_FILE" 2>&1 &
        FIREFOX_LAUNCH_PID=$!

        # Firefox creates the profile during startup. Wait for that to happen
        # before asking the user to close it and continuing with tweaks.sh.
        for _ in {1..30}; do
            firefox_profile_initialized && break
            sleep 1
        done

        if ! firefox_profile_initialized; then
            wait "$FIREFOX_LAUNCH_PID" 2>/dev/null || true
            fail "Firefox could not initialise its default profile. See $LOG_FILE"
        fi

        printf 'Firefox is ready.\n'
        confirm_firefox_closed
        wait "$FIREFOX_LAUNCH_PID" 2>/dev/null || true
    fi

    if ! firefox_profile_initialized; then
        fail "Firefox did not create a usable default profile."
    fi

    FIREFOX_THEME_TMP=$(mktemp -d)
    if ! cp -a "$FIREFOX_REPO/." "$FIREFOX_THEME_TMP/" >> "$LOG_FILE" 2>&1; then
        rm -rf "$FIREFOX_THEME_TMP"
        fail "The MacTahoe Firefox files could not be prepared."
    fi
    chmod -R u+rwX "$FIREFOX_THEME_TMP"

    cd "$FIREFOX_THEME_TMP" || fail "Could not open the MacTahoe Firefox files."
    ./tweaks.sh -f
    FIREFOX_STATUS=$?
    cd "$HOME" || true
    rm -rf "$FIREFOX_THEME_TMP"
    [[ $FIREFOX_STATUS -eq 0 ]] || \
        fail "MacTahoe Firefox styling failed. Review the output above."

    if ! connect_firefox_theme_to_profiles; then
        fail "MacTahoe Firefox styling did not connect to a usable Firefox profile."
    fi
    firefox_styling_applied || \
        fail "MacTahoe Firefox styling could not be verified in every Firefox profile."

    mkdir -p "$(dirname "$FIREFOX_SENTINEL")"
    touch "$FIREFOX_SENTINEL"
elif [[ "$INSTALL_FIREFOX" == true ]]; then
    progress 55 "MacTahoe Firefox styling is already installed."
fi

if [[ "$REMOVE_FIREFOX" == true ]]; then
    if firefox_profile_initialized; then
        progress 55 "Removing MacTahoe Firefox styling…"
        firefox_is_running && confirm_firefox_closed

        FIREFOX_REMOVE_TMP=$(mktemp -d)
        if ! cp -a "$FIREFOX_REPO/." "$FIREFOX_REMOVE_TMP/" >> "$LOG_FILE" 2>&1; then
            rm -rf "$FIREFOX_REMOVE_TMP"
            fail "The MacTahoe Firefox files could not be prepared."
        fi
        chmod -R u+rwX "$FIREFOX_REMOVE_TMP"

        cd "$FIREFOX_REMOVE_TMP" || fail "Could not open the MacTahoe Firefox files."
        ./tweaks.sh -f -r
        FIREFOX_REMOVE_STATUS=$?
        cd "$HOME" || true
        rm -rf "$FIREFOX_REMOVE_TMP"
        [[ $FIREFOX_REMOVE_STATUS -eq 0 ]] || \
            fail "MacTahoe Firefox styling could not be removed."
    else
        progress 55 "Firefox has no profile to remove styling from."
    fi
    rm -f "$FIREFOX_SENTINEL"
fi

if [[ "$INSTALL_APPS" == true || "$REPLACE_FLATPAKS" == true ]]; then
    progress 65 "Checking the installed Flatpak applications…"
    INSTALLED_APPS_OUTPUT=$(flatpak list --system --app \
        --columns=application,origin 2>> "$LOG_FILE") || \
        fail "The installed Flatpak applications could not be checked. See $LOG_FILE"
    declare -A INSTALLED_APPS=()
    declare -A APP_ORIGINS=()
    while IFS=$'\t' read -r app origin; do
        [[ -n "$app" ]] || continue
        INSTALLED_APPS["$app"]=true
        APP_ORIGINS["$app"]="$origin"
    done <<< "$INSTALLED_APPS_OUTPUT"
fi

if [[ "$INSTALL_APPS" == true ]]; then
    MISSING_APPS=()
    for app in "${FLATPAKS[@]}"; do
        if [[ -z "${INSTALLED_APPS[$app]+present}" ]]; then
            MISSING_APPS+=("$app")
        fi
    done

    if (( ${#MISSING_APPS[@]} )); then
        progress 75 "Restoring ${#MISSING_APPS[@]} default GNOME applications from Flathub…"
        if ! flatpak install --system --noninteractive --assumeyes flathub \
            "${MISSING_APPS[@]}" >> "$LOG_FILE" 2>&1; then
            fail "Some default applications could not be installed. See $LOG_FILE"
        fi
    else
        progress 80 "All default GNOME Flatpaks are already installed."
    fi
fi

if [[ "$REPLACE_FLATPAKS" == true ]]; then
    progress 82 "Finding Flathub equivalents for installed applications…"
    FLATHUB_APPS_OUTPUT=$(flatpak remote-ls --system --app \
        --columns=application flathub 2>> "$LOG_FILE") || \
        fail "The applications available from Flathub could not be checked. See $LOG_FILE"
    declare -A FLATHUB_APPS=()
    while IFS= read -r app; do
        [[ -n "$app" ]] && FLATHUB_APPS["$app"]=true
    done <<< "$FLATHUB_APPS_OUTPUT"

    APPS_TO_REPLACE=()
    for app in "${!INSTALLED_APPS[@]}"; do
        if [[ "${APP_ORIGINS[$app]}" != flathub && \
            -n "${FLATHUB_APPS[$app]+present}" ]]; then
            APPS_TO_REPLACE+=("$app")
        fi
    done

    if (( ${#APPS_TO_REPLACE[@]} )); then
        progress 88 "Replacing ${#APPS_TO_REPLACE[@]} Flatpak applications with Flathub equivalents…"
        # Deliberately omit --delete-data so ~/.var/app data and saved
        # permissions survive the switch to the Flathub version.
        if ! flatpak uninstall --system --app --noninteractive --assumeyes \
            "${APPS_TO_REPLACE[@]}" >> "$LOG_FILE" 2>&1; then
            fail "Some Flatpak applications could not be removed for replacement. See $LOG_FILE"
        fi
        if ! flatpak install --system --app --noninteractive --assumeyes \
            flathub "${APPS_TO_REPLACE[@]}" >> "$LOG_FILE" 2>&1; then
            fail "Some Flatpak applications were removed but could not be reinstalled. See $LOG_FILE"
        fi
    else
        progress 90 "No installed Flatpaks need replacing."
    fi
fi

touch "$DONE_FILE"
touch "$SUCCESS_FILE"
if [[ "$REMOVE_TOSHY" == true || "$REMOVE_FIREFOX" == true || "$REVERT_DESKTOP_THEME" == true ]]; then
    progress 100 "Removal complete. The selected components were removed or reset."
else
    progress 100 "Setup complete. The selected components are ready."
fi
printf '\nMacTahoe and WhiteSur themes are available in GNOME Tweaks under Appearance.\n'
wait_to_close
