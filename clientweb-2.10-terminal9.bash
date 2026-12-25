# terminal9-reload-on-install
# ClientWeb integration for Terminal9's interactive Bash panes.
[[ ${BASH_VERSION-} ]] || return 0

# Kodachi permits some passwordless sudo commands. Check the same operation
# without a ticket, then require fresh validation on every launch.
_terminal9_clientweb_authenticate() {
    # Inside a 9sandbox pane sudo cannot run (no_new_privs) and there is no
    # privilege to gate; skip the load-time password check. Installs still
    # authenticate on the host.
    if [[ ${TERMINAL9_SANDBOX-} == 1 && ${1-} != install ]]; then
        return 0
    fi
    if (( EUID == 0 )) || /usr/bin/sudo -n -k -- /usr/bin/id -u >/dev/null 2>&1; then
        printf 'clientweb requires a desktop user with password-protected sudo.\n' >&2
        return 1
    fi
    # Terminal9 validates sudo after the user confirms the installation.
    if [[ ${1-} == install ]] && /usr/bin/sudo -n -- /usr/bin/id -u >/dev/null 2>&1; then
        return 0
    fi
    /usr/bin/sudo -k -- /usr/bin/id -u >/dev/null
}

_terminal9_clientweb_plugin_source=${BASH_SOURCE[0]}
_terminal9_clientweb_plugin_dir=${_terminal9_clientweb_plugin_source%/*}
[[ $_terminal9_clientweb_plugin_dir == "$_terminal9_clientweb_plugin_source" ]] &&
    _terminal9_clientweb_plugin_dir=.
_terminal9_clientweb_plugin_dir=$(
    cd -- "$_terminal9_clientweb_plugin_dir" 2>/dev/null && pwd -P
)
[[ -n $_terminal9_clientweb_plugin_dir ]] ||
    _terminal9_clientweb_plugin_dir=$HOME/CascadeProjects/clientweb_terminal9_plugin-2.10
unset _terminal9_clientweb_plugin_source

_terminal9_clientweb_resolve_root() {
    local candidate="" launcher_root=${CLIENTWEB_LAUNCHER:-}
    if [[ -n $launcher_root ]]; then
        launcher_root=${launcher_root%/*}
        [[ $launcher_root == "${CLIENTWEB_LAUNCHER:-}" ]] && launcher_root=.
    fi
    for candidate in \
        "${CLIENTWEB_PLUGIN_ROOT:-}" \
        "$launcher_root" \
        "$_terminal9_clientweb_plugin_dir" \
        "$HOME/CascadeProjects/terminal9-kodachi/clientweb_terminal9_plugin-2.10" \
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.10"; do
        [[ -n $candidate ]] || continue
        if [[ -x $candidate/clientweb &&
              ( ( -f $candidate/clientweb-app.cpp && -f $candidate/cef/cef_browser_helper.cpp ) ||
                ( ( -f $candidate/clientweb-native.so || -f $candidate/clientweb-2.10-native.so ) &&
                  -x $candidate/cef-browser-helper.bin ) ) ]]; then
            (cd -- "$candidate" 2>/dev/null && pwd -P)
            return
        fi
    done
}

_terminal9_clientweb_resolve_launcher() {
    local root launcher_root
    root=$(_terminal9_clientweb_resolve_root)
    [[ -n $root ]] || return 1
    if [[ -n ${CLIENTWEB_LAUNCHER:-} ]]; then
        launcher_root=${CLIENTWEB_LAUNCHER%/*}
        [[ $launcher_root == "$CLIENTWEB_LAUNCHER" ]] && launcher_root=.
        launcher_root=$(cd -- "$launcher_root" 2>/dev/null && pwd -P)
        if [[ -x $CLIENTWEB_LAUNCHER && $launcher_root == "$root" ]]; then
            printf '%s\n' "$CLIENTWEB_LAUNCHER"
            return
        fi
    fi
    printf '%s\n' "$root/clientweb"
}

_terminal9_clientweb_check_launcher() {
    local root launcher
    root=$(_terminal9_clientweb_resolve_root)
    if [[ -z $root ]]; then
        printf 'ClientWeb 2.10: CEF checkout not found; refusing to fall back to the legacy WebKit version 2.3 checkout.\n' >&2
        return 127
    fi
    launcher=$(_terminal9_clientweb_resolve_launcher)
    if [[ -z $launcher || ! -x $launcher ]]; then
        printf 'ClientWeb 2.10: launcher not found in the CEF checkout %s.\n' "$root" >&2
        return 127
    fi
    printf '%s\n' "$launcher"
}

_terminal9_clientweb_remove_legacy_user_launcher() {
    local legacy_launcher
    legacy_launcher=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins/clientweb-terminal9.bash
    if [[ -d $legacy_launcher && ! -L $legacy_launcher ]]; then
        printf 'ClientWeb 2.10: refusing to remove a directory at %s.\n' \
            "$legacy_launcher" >&2
        return 1
    fi
    if [[ -e $legacy_launcher || -L $legacy_launcher ]]; then
        if ! rm -f -- "$legacy_launcher"; then
            printf 'ClientWeb 2.10: could not remove the installed legacy launcher %s.\n' \
                "$legacy_launcher" >&2
            return 1
        fi
    fi
}

_terminal9_clientweb_remove_legacy_user_module() {
    local plugin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins
    local legacy_module=$plugin_dir/clientweb-native.so
    [[ -d $plugin_dir ]] || return 0
    if [[ -d $legacy_module && ! -L $legacy_module ]]; then
        printf 'ClientWeb 2.10: refusing to remove a directory at %s.\n' \
            "$legacy_module" >&2
        return 1
    fi
    if [[ -e $legacy_module || -L $legacy_module ]]; then
        if ! rm -f -- "$legacy_module"; then
            printf 'ClientWeb 2.10: could not remove the installed legacy module %s.\n' \
                "$legacy_module" >&2
            return 1
        fi
    fi
}

_terminal9_clientweb_migrate_legacy_cli() {
    local root legacy_cli legacy_target
    root=$(_terminal9_clientweb_resolve_root)
    legacy_cli=$HOME/.local/bin/clientweb
    [[ -n $root && -L $legacy_cli ]] || return 0
    legacy_target=$(readlink -f -- "$legacy_cli" 2>/dev/null) || return 0
    case $legacy_target in
        "$HOME/CascadeProjects/clientweb-1.0/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.0/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.1/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.2/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.3/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.4/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.5/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.6/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.7/clientweb"|\
        "$HOME/CascadeProjects/clientweb_terminal9_plugin-2.8/clientweb")
            if [[ ! -x $root/clientweb ]]; then
                printf 'ClientWeb 2.10: cannot update legacy command link; 2.10 launcher is missing.\n' >&2
                return 1
            fi
            if ! ln -sfn -- "$root/clientweb" "$legacy_cli"; then
                printf 'ClientWeb 2.10: could not update the legacy command link %s.\n' \
                    "$legacy_cli" >&2
                return 1
            fi
            ;;
    esac
}

_terminal9_clientweb_write_cleanup_manifest() {
    local plugin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins
    local manifest=$plugin_dir/clientweb-2.10-terminal9.bash.manifest
    local temporary
    if [[ -L $plugin_dir || ( -e $plugin_dir && ! -d $plugin_dir ) ||
          -L $manifest || -d $manifest ]]; then
        printf 'ClientWeb 2.10: unsafe plugin cleanup manifest path: %s\n' \
            "$manifest" >&2
        return 1
    fi
    mkdir -p -m 700 -- "$plugin_dir" || return 1
    temporary=$(mktemp "$plugin_dir/.clientweb-2.10-cleanup.XXXXXX") || return 1
    if ! {
        printf 'terminal9-plugin-cleanup-v1\n'
        printf 'file clientweb-2.10-native.so\n'
        printf 'file clientweb-native.so\n'
        printf 'file clientweb\nfile clientweb-app\n'
        printf 'file cef-browser-helper.bin\n'
        if [[ -f $plugin_dir/clientweb-2.10-cef/.clientweb-runtime ]]; then
            printf 'dir clientweb-2.10-cef\n'
        fi
        printf 'data clientweb-2.10\n'
        printf 'data clientweb\n'
    } > "$temporary" ||
       ! chmod 600 -- "$temporary" ||
       ! mv -f -- "$temporary" "$manifest"; then
        rm -f -- "$temporary"
        printf 'ClientWeb 2.10: could not register the plugin cleanup manifest.\n' >&2
        return 1
    fi
}

_terminal9_clientweb_forget_prior_versions() {
    # Upgrade path: delete the bundle files earlier clientweb-*.bash versions
    # registered in their own cleanup manifests (the same format `delete
    # plugins` consumes), then remove the old loader + manifest. Shared data
    # ids (bookmarks/history under `data clientweb`) are kept; only
    # version-specific data dirs go away.
    local plugin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins
    local data_root=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugin-data
    local launcher manifest line header_seen kind value extra target removed=0 cand
    [[ -d $plugin_dir && ! -L $plugin_dir ]] || return 0
    for launcher in "$plugin_dir"/clientweb-*-terminal9.bash; do
        [[ -f $launcher && ! -L $launcher ]] || continue
        [[ $launcher == "$plugin_dir/clientweb-2.10-terminal9.bash" ]] && continue
        # Only forget strictly-older loaders: an older copy that gets loaded
        # later must not delete a newer installed version.
        cand=${launcher##*/}; cand=${cand#clientweb-}; cand=${cand%-terminal9.bash}
        [[ -n $cand && $cand != 2.10 ]] || continue
        [[ $(printf '%s\n2.10\n' "$cand" | sort -V | head -1) == "$cand" ]] || continue
        manifest=$launcher.manifest
        if [[ -f $manifest && ! -L $manifest && -r $manifest ]]; then
            header_seen=0
            while IFS= read -r line || [[ -n $line ]]; do
                if (( ! header_seen )); then
                    [[ $line == terminal9-plugin-cleanup-v1 ]] || break
                    header_seen=1
                    continue
                fi
                [[ -z $line || $line == \#* ]] && continue
                read -r kind value extra <<< "$line"
                [[ -n $value && -z $extra &&
                   $value =~ ^[A-Za-z0-9._-]+$ &&
                   $value != . && $value != .. ]] || continue
                case $kind in
                    file)
                        target=$plugin_dir/$value
                        if [[ -f $target || -L $target ]]; then
                            rm -f -- "$target" 2>/dev/null
                        fi
                        ;;
                    dir)
                        target=$plugin_dir/$value
                        if [[ -d $target && ! -L $target ]]; then
                            rm -rf -- "$target" 2>/dev/null
                        elif [[ -L $target ]]; then
                            rm -f -- "$target" 2>/dev/null
                        fi
                        ;;
                    data)
                        # Keep shared plugin data; drop only versioned dirs.
                        if [[ $value == clientweb-[0-9]* &&
                              ! -L $data_root/$value &&
                              -d $data_root/$value ]]; then
                            rm -rf -- "$data_root/$value" 2>/dev/null
                        fi
                        ;;
                esac
            done < "$manifest"
        fi
        rm -f -- "$launcher" "$manifest" 2>/dev/null
        removed=1
        printf 'ClientWeb 2.10: removed earlier plugin %s.\n' \
            "${launcher##*/}" >&2
    done
    return 0
}

_terminal9_clientweb_prepare_module() {
    local root=$1 module helper installed_module installed_helper
    local native_plugin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins
    if [[ $root -ef $native_plugin_dir ]]; then
        [[ -f $root/clientweb-2.10-native.so && -x $root/cef-browser-helper.bin ]] || {
            printf 'ClientWeb: reinstall from the complete bundle.\n' >&2
            return 1
        }
        return 0
    fi
    module=$root/clientweb-native.so
    helper=$root/cef-browser-helper.bin
    if [[ ! -f $module || ! -x $helper ||
          $root/Makefile -nt $module || $root/Makefile -nt $helper ||
          $root/clientweb-app.cpp -nt $module ||
          $root/terminal9-window-controls.h -nt $module ||
          $root/cef/runtime.h -nt $helper ||
          $root/cef/cef_browser_helper.cpp -nt $helper ]]; then
        if ! make -C "$root" clientweb-native-plugin; then
            printf 'ClientWeb: could not build the native Chromium plugin.\n' >&2
            return 1
        fi
    fi
    if [[ ! -f $module || ! -x $helper ]]; then
        printf 'ClientWeb: plugin build did not produce the native module and CEF helper in %s.\n' \
            "$root" >&2
        return 1
    fi
    installed_module=$native_plugin_dir/clientweb-2.10-native.so
    installed_helper=$native_plugin_dir/cef-browser-helper.bin
    if [[ ! -f $installed_module ]] || ! cmp -s "$module" "$installed_module"; then
        if ! install -DTm755 -- "$module" "$installed_module"; then
            printf 'ClientWeb: could not install the native plugin to %s.\n' \
                "$native_plugin_dir" >&2
            return 1
        fi
    fi
    if [[ ! -x $installed_helper ]] || ! cmp -s "$helper" "$installed_helper"; then
        if ! install -DTm755 -- "$helper" "$installed_helper"; then
            printf 'ClientWeb: could not install the CEF helper to %s.\n' \
                "$native_plugin_dir" >&2
            return 1
        fi
    fi
}

_terminal9_clientweb_install_runtime() (
    local runtime=$1/clientweb-2.10-cef target=$2/clientweb-2.10-cef staging
    [[ -d $runtime ]] || return 0  # Source builds can use the development SDK.
    [[ -s $runtime/libcef.so && -d $runtime/locales && -f $runtime/.clientweb-runtime ]] || return 1
    if [[ -L $target || ( -e $target && ! -f $target/.clientweb-runtime ) ]]; then
        printf 'ClientWeb: unexpected runtime directory at %s\n' "$target" >&2
        return 1
    fi
    if [[ -d $target ]] && diff -qr -- "$runtime" "$target" >/dev/null; then
        return 0
    fi
    staging=$(mktemp -d "$2/.clientweb-runtime.XXXXXXXX") || return 1
    trap 'rm -rf -- "$staging"' EXIT
    cp -a -- "$runtime" "$staging/new" || return 1
    if [[ -d $target ]]; then
        mv -T -- "$target" "$staging/old" || return 1
    fi
    if ! mv -T -- "$staging/new" "$target"; then
        [[ ! -d $staging/old ]] || mv -T -- "$staging/old" "$target" || trap - EXIT
        return 1
    fi
)

_terminal9_clientweb_install_bundle() {
    local root
    root=$(cd -- "$(dirname -- "$1")" && pwd -P) || return 1
    local plugin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins
    if [[ $root -ef $plugin_dir || ! -x $root/clientweb || -L $plugin_dir ]]; then
        printf 'ClientWeb: install from the complete bundle.\n' >&2
        return 1
    fi
    _terminal9_clientweb_authenticate install || return 1
    _terminal9_clientweb_forget_prior_versions || return 1
    _terminal9_clientweb_prepare_module "$root" || return 1
    _terminal9_clientweb_install_runtime "$root" "$plugin_dir" || return 1
    if [[ -f $root/clientweb-app.cpp && ( ! -x $root/clientweb-app ||
          $root/clientweb-app.cpp -nt $root/clientweb-app ) ]]; then
        make -C "$root" clientweb-app || return 1
    fi
    install -m755 -T -- "$root/clientweb" "$plugin_dir/clientweb" || return 1
    if [[ -x $root/clientweb-app ]]; then
        install -m755 -T -- "$root/clientweb-app" "$plugin_dir/clientweb-app" || return 1
    fi
}

if [[ ${FUNCNAME[1]-} == plugin && -n ${source_file-} ]]; then
    _terminal9_clientweb_install_bundle "$source_file" || return 1
fi

if _terminal9_clientweb_check_launcher >/dev/null; then
    _terminal9_clientweb_migrate_legacy_cli || return 1
    _terminal9_clientweb_remove_legacy_user_launcher || return 1
    _terminal9_clientweb_remove_legacy_user_module || return 1
    _terminal9_clientweb_write_cleanup_manifest || return 1
    _terminal9_clientweb_forget_prior_versions
else
    return 1
fi

_terminal9_clientweb_resolve_terminal9() {
    if [[ ${TERMINAL9_NATIVE_PLUGIN_SUPPORTED:-} == 1 &&
            -n ${TERMINAL9_BIN:-} && -x $TERMINAL9_BIN ]]; then
        # Prefer the running native-capable host over a stale user override.
        printf '%s\n' "$TERMINAL9_BIN"
        return
    fi
    local host version
    for version in 3.1_kodachi 3.1 3.0_kodachi 3.0 2.8.18 2.8.17 2.8.10 2.8.8 2.8.7 2.8.6 2.8.5; do
        host=$HOME/CascadeProjects/terminal9-$version/terminal9
        if [[ -f $host && -x $host ]]; then
            printf '%s\n' "$host"
            return
        fi
    done
    if [[ -n ${TERMINAL9_BINARY:-} && -x $TERMINAL9_BINARY ]]; then
        printf '%s\n' "$TERMINAL9_BINARY"
    elif [[ -z ${TERMINAL9_PANE_SOCKET:-} ]]; then
        type -P terminal9 || [[ ! -x $HOME/.local/bin/terminal9 ]] ||
            printf '%s\n' "$HOME/.local/bin/terminal9"
    fi
}

clientweb_gui() {
    local launcher
    _terminal9_clientweb_authenticate || return 1
    launcher=$(_terminal9_clientweb_check_launcher) || return
    "$launcher" "$@"
}

# Explicit text mode remains available; graphical embedding is the default.
clientweb_here() {
    local launcher
    _terminal9_clientweb_authenticate || return 1
    launcher=$(_terminal9_clientweb_check_launcher) || return
    "$launcher" --text "$@"
}

_terminal9_clientweb_open_native_window() {
    local target=${1-}
    local private_mode=${2:-0}
    local search=${3:-0}
    local launcher root terminal9_bin native_plugin_dir
    _terminal9_clientweb_authenticate || return 1
    launcher=$(_terminal9_clientweb_check_launcher) || return
    root=$(_terminal9_clientweb_resolve_root)
    if [[ -z $root ]]; then
        printf 'ClientWeb: plugin root not found; set CLIENTWEB_PLUGIN_ROOT.\n' >&2
        return 127
    fi

    if [[ $search == 1 ]]; then
        target=$(python3 -c \
            'import sys, urllib.parse; print("https://duckduckgo.com/?" + urllib.parse.urlencode({"q": sys.argv[1]}))' \
            "$target") || return
    elif [[ -n $target ]]; then
        target=$("$launcher" --normalize-target "$target") || return
    else
        target=$("$launcher" homepage) || return
    fi

    _terminal9_clientweb_prepare_module "$root" || return 1
    native_plugin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/terminal9/plugins
    terminal9_bin=$(_terminal9_clientweb_resolve_terminal9)
    if [[ -z $terminal9_bin ]]; then
        printf 'ClientWeb: native plugins require Terminal9 2.8.5 or newer. Set TERMINAL9_BINARY to its executable.\n' >&2
        return 127
    fi

    # Inherit the spawning pane's privacy: env marks a private plugin pane;
    # 9private status covers a regular pane toggled private after spawn.
    local TERMINAL9_PANE_PRIVATE=${TERMINAL9_PANE_PRIVATE:-}
    if [[ $TERMINAL9_PANE_PRIVATE != 1 &&
          $(9private status 2>/dev/null) == *": on" ]]; then
        TERMINAL9_PANE_PRIVATE=1
    fi
    # Self-owned window: drop the inherited TERM9_OWNER so an ancestor
    # window's close-child-windows cannot reach the plugin window. The
    # plugin window's own pane stamps TERM9_OWNER=<this pid> instead.
    local -a window=(
        env -u TERM9_OWNER
        TERMINAL9_WINDOW_PLUGIN=clientweb-2.10
        TERMINAL9_PANE_PRIVATE="${TERMINAL9_PANE_PRIVATE:-}"
        TERMINAL9_NATIVE_PLUGIN_DIR="$native_plugin_dir"
        TERMINAL9_WINDOW_TARGET="$target"
        TERMINAL9_WINDOW_PRIVATE="$private_mode"
        CLIENTWEB_INITIAL_URL="$target"
        CLIENTWEB_INITIAL_PRIVATE="$private_mode"
        "$terminal9_bin"
    )
    # Finish authentication and setup in the pane. Detach the window and
    # its helpers so later Chromium output cannot overwrite the new prompt.
    if [[ $- == *i* ]]; then
        /usr/bin/setsid --fork "${window[@]}" </dev/null >/dev/null 2>&1
    else
        "${window[@]}"
    fi
}

clientweb_window() {
    _terminal9_clientweb_open_native_window "${*}" 0 0
}

clientweb() {
    if [[ $# -eq 0 ]]; then
        clientweb_window
        return
    fi
    case $1 in
        --gui)
            shift
            clientweb_gui "$@"
            ;;
        --text)
            shift
            clientweb_here "$@"
            ;;
        --private)
            shift
            if [[ $# -eq 0 ]]; then
                printf 'Usage: clientweb --private <address or search terms>\n' >&2
                return 2
            fi
            _terminal9_clientweb_open_native_window "$*" 1 0
            ;;
        --search)
            shift
            if [[ $# -eq 0 ]]; then
                printf 'Usage: clientweb --search <search terms>\n' >&2
                return 2
            fi
            _terminal9_clientweb_open_native_window "$*" 0 1
            ;;
        --dump|hash|help|--help|-h|--version|--normalize-target|--history-list|--history-clear|--history-get|--history-delete|--bookmark-add|--close|--back|--forward|--private-mode-on|--private-mode-off|--hide|--unhide|homepage|traceroute|traceroute6|tracepath|tracepath6|ipconfig|ping|ping6|myip|bookmarks|ip|route|arp|whois|rdap|httping|nmcli|nmtui|networkctl|dig|nslookup|host|delv|getent|avahi-browse|avahi-resolve|ss|netstat|lsof|fuser|nc|netcat|socat|telnet|bmon|nstat|curl|wget|lynx|openssl|ssh|scp|sftp|sshfs|ssh-keygen|ssh-copy-id|ssh-agent|ssh-add|ssh-keyscan|wg|wg-quick|cloudflared|bluetoothctl|btmon|btmgmt|hciconfig|hcitool|hostname|hostnamectl|lsusb|lspci|dmesg|lsmod|journalctl|systemctl|next-tab|prev-tab|reopen-tab|list-tabs|switch-tab|duplicate-tab|new-window|private-window|fullscreen|zoom-in|zoom-out|zoom-reset|find|print|save-page|view-source|screenshot|reader-mode|copy-url|mute|unmute|clear-cache|clear-cookies|clear-storage|clear-session|block-cookies|block-trackers|block-javascript|block-popups|https-only|certificate|permissions|proxy|user-agent|disable-webrtc|downloads|download|cancel-download|pause-download|resume-download)
            local launcher
            _terminal9_clientweb_authenticate || return 1
            launcher=$(_terminal9_clientweb_check_launcher) || return
            "$launcher" "$@"
            ;;
        -*)
            local launcher
            _terminal9_clientweb_authenticate || return 1
            launcher=$(_terminal9_clientweb_check_launcher) || return
            "$launcher" "$@"
            ;;
        *)
            clientweb_window "$*"
            ;;
    esac
}

hashfile() {
    if [[ $# -eq 0 ]]; then
        printf 'Usage: hashfile [--algorithm TYPE] FILE...\n' >&2
        return 2
    fi
    local launcher
    _terminal9_clientweb_authenticate || return 1
    launcher=$(_terminal9_clientweb_check_launcher) || return
    "$launcher" hash "$@"
}

url() {
    if [[ $# -eq 0 ]]; then
        printf 'Usage: url [private] <address or search terms>\n' >&2
        return 2
    fi
    if [[ $1 == private ]]; then
        shift
        if [[ $# -eq 0 ]]; then
            printf 'Usage: url private <address or search terms>\n' >&2
            return 2
        fi
        _terminal9_clientweb_open_native_window "$*" 1 0
    else
        clientweb_window "$*"
    fi
}

# Extend 9help while this plugin is loaded: register a help section and
# install the shared dispatcher — it prints the stock 9help output followed
# by every registered plugin section. Registering and redefining are
# idempotent, so plugin load/reload order can never drop or duplicate a
# section.
_terminal9_clientweb_help_section() {
    printf '\n'
    printf '%s\n' "CLIentWeb (clientweb)"
    local launcher
    launcher=$(_terminal9_clientweb_resolve_launcher 2>/dev/null)
    if [[ -n $launcher && -x $launcher ]]; then
        "$launcher" --help
    else
        cat <<'HELP'
  clientweb [address]
      Open the CLIentWeb window: a Terminal9 pane on top (all 9*
      commands work) and a Chromium browser below. Inside that pane,
      `clientweb --help` / `9help` lists every command.
HELP
    fi
}
# Regular Terminal9 panes get plain 9help; only the plugin's own pane
# (identified by its control socket) registers the extra section.
if [[ -n ${CLIENTWEB_SOCKET:-} ]]; then
    case " ${TERMINAL9_9HELP_SECTIONS[*]-} " in
        *" _terminal9_clientweb_help_section "*) ;;
        *) TERMINAL9_9HELP_SECTIONS+=(_terminal9_clientweb_help_section) ;;
    esac
fi
9help() {
    command 9help "$@"
    local fn
    for fn in ${TERMINAL9_9HELP_SECTIONS[@]-}; do
        declare -F "$fn" >/dev/null 2>&1 && "$fn"
    done
}

# Any pane: a bare web address goes to the browser. Inside the CLIentWeb
# pane it navigates the current tab over the pane socket; elsewhere it
# opens a new CLIentWeb window. Anything that does not look like an
# address still reports 'command not found'.
command_not_found_handle() {
    local input=$1
    if [[ $# -eq 1 && ( $input =~ ^[a-zA-Z][a-zA-Z0-9+.-]*:// ||
          $input =~ ^localhost[:/] || $input == localhost ||
          $input =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}[:/]? ||
          $input =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}[:/]? ) ]]; then
        if [[ -n ${CLIENTWEB_SOCKET:-} ]]; then
            local launcher
            launcher=$(_terminal9_clientweb_check_launcher) || return 1
            if "$launcher" --normalize-target "$input" >/dev/null 2>&1; then
                "$launcher" "$input"
                return
            fi
        elif declare -F clientweb >/dev/null; then
            clientweb "$input"
            return
        fi
    fi
    printf 'bash: %s: command not found\n' "$1" >&2
    return 127
}
