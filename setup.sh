#!/bin/bash

#############################################
#                                           #
#  My excessive Kali setup script.          #
#                                           #
#  curl -Lo setup.sh https://bit.ly/2IO6kKN #
#                                           #
#  Don't @ me.                              #
#                                           #
#############################################

# Installs Ansible, upgrades the machine, turns the flags below into
# settings (group_vars/all.yml) and runs the playbook (site.yml) on this
# machine or, with --host, on another one over SSH.

usage () {
    echo -e "\e[94m$0 [-d] [-l] [-u USER] [-g] [-s USER] [-k URL] [-K URL] [--insecure] [-c] [-b] [-a] [-r] [-q] [long options] [-- ANSIBLE-OPTIONS]\e[0m"
    echo -e "\t-d Don't pull any container images."
    echo -e "\t-l Don't setup a user to log in automatically."
    echo -e "\t-u USER The account to set up (and log in automatically). Defaults to kali (if present) or the account that ran sudo."
    echo -e "\t-g Don't clone select repos from github to /opt."
    echo -e "\t-s USER Install SSH Keys for USER from github.com and turn sshd on."
    echo -e "\t-k URL Pull a SSH private key from an HTTP(S) URL (basic auth optional:"
    echo -e "\t   https://user:password@host/key). Also pulls URL.pub if it exists."
    echo -e "\t   Turns sshd on. Prompts if user given without password."
    echo -e "\t   Falls back to the SSHKEYURL environment variable (use sudo -E)."
    echo -e "\t-K URL Pull the API keys file for ~/.bashrc.d the same way (env: APIKEY_URL)."
    echo -e "\t--insecure Don't verify TLS certs for -k/-K pulls."
    echo -e "\t-c Don't update config dotfiles (vim, terminator, etc)."
    echo -e "\t-b Skip pulling Exploit Database's Binary Exploits."
    echo -e "\t-a Install AI tooling (Claude Code, opencode, litellm)."
    echo -e "\t-r Install Chrome Remote Desktop. Masks lightdm so the GUI only runs inside CRD."
    echo -e "\t-q Don't show debug messages"
    echo -e "\t-h This message"
    echo -e "\t--full The full build: virtualization, development and analysis tools."
    echo -e "\t--tools \"PKG ...\" Kali tool sets or packages to install (kali-linux-headless, kali-linux-default, ...)."
    echo -e "\t--no-desktop No Xfce, login screen or desktop applications."
    echo -e "\t--libreoffice Install LibreOffice."
    echo -e "\t--gcloud Install the Google Cloud CLI."
    echo -e "\t--sound, --bluetooth, --battery PipeWire, BlueZ, a battery meter."
    echo -e "\t--timezone ZONE Set the timezone (America/New_York)."
    echo -e "\t--ssh-no-password sshd takes keys only. Make sure a key works first."
    echo -e "\t--lowercase-home ~/downloads instead of ~/Downloads, and so on."
    echo -e "\t--keep-shell Don't switch root and the user from zsh to bash."
    echo -e "\t--host [USER@]HOST Set up HOST over SSH instead of this machine (USER: the account to log in as)."
    echo -e "\t--beta Download the beta branch when this script runs without its playbook."
    echo -e "\t-- ANSIBLE-OPTIONS Passed to ansible-playbook: --check --diff (dry run), -K (sudo password), -e ..."
    exit 1
}

debug () {
    if [[ $verbose -eq 1 ]]; then
        echo -e "\e[92mDebug:  $1\e[0m"
        sleep 1
    fi
}

warn () {
    echo -e "\e[93mWARNING:  $1\e[0m"
    if [[ $2 =~ exitnow ]]; then
        exit 1
    fi
    sleep 1
}

# Variables and settings
export DEBIAN_FRONTEND=noninteractive

# Piping apt output to null since the -q flag doesn't get passed to the underlying dpkg for some reason.
# STDERR should still show.
# Keep changed config files, take new ones where unchanged. No --allow-* flags:
# an upgrade that would remove an essential package, change a held one or
# downgrade one stops instead (update-system.sh --force-unsafe has them).
# DPkg::Lock::Timeout: apt waits for dpkg's locks itself (apt_wait can miss a
# process that takes them just after it looked).
aptopts=(-o Dpkg::Options::=--force-confold -o Dpkg::Options::=--force-confdef -o DPkg::Lock::Timeout=3600)
apt_lockfiles=(/var/lib/apt/lists/lock /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/cache/apt/archives/lock)

# Waits while another apt or dpkg (Kali's automatic update, a package manager
# in another window) holds apt's locks; interrupting it could break dpkg.
# apt-get update doesn't wait for its lock by itself. The locks are read from
# /proc/locks, which needs no extra tool. By inode only: its device numbers
# aren't stat's on btrfs, and a stray match only makes this wait.
apt_wait () {
    local f ids=() said
    for f in "${apt_lockfiles[@]}"; do
        [[ -e $f ]] && ids+=(-e ":$(stat -c %i "$f") ")
    done
    while (( ${#ids[@]} )) && grep -qF "${ids[@]}" /proc/locks; do
        [[ $said ]] || warn "Another apt or dpkg is running; waiting for it to finish (Ctrl-C to give up)."
        said=1
        sleep 5
    done
}

apt_update () {
    apt_wait
    apt-get -yq update >/dev/null || warn "Error in apt-get update" exitnow
}

apt_install () {
    apt_wait
    apt-get "${aptopts[@]}" -yq install "$@" >/dev/null || warn "Error when trying to install packages: $*" exitnow
}

apt_upgrade () {
    apt_wait
    apt-get "${aptopts[@]}" -yq dist-upgrade >/dev/null || warn "Error in updating installed packages." exitnow
}

# Pull $1 (http(s)://[user[:pass]@]host/path) to $2 with mode ${3:-600}.
# curl parses embedded credentials itself and prompts if only a user is given.
pull_url () {
    local url=$1 dest=$2 mode=${3:-600}
    local args=(-fsSL)
    [[ $insecure ]] && args+=(--insecure)
    curl "${args[@]}" "$url" -o "$dest" || { rm -f "$dest"; return 1; }
    chmod "$mode" "$dest"
}

# A JSON string, for the settings handed to ansible-playbook.
jstr () {
    local s=${1//\\/\\\\}
    printf '"%s"' "${s//\"/\\\"}"
}

# Settings for the playbook: set_var NAME JSON-VALUE.
set_var () {
    vars+=("\"$1\": $2")
}

verbose=1
unset skipcontainers skipautologin skipgithub sshuser skipdotfiles skipbinsploits installai installcrd sshkeyurl apikeyurl insecure autologinuser remotehost beta
vars=() ansibleargs=() args=()
# Long options first; getopts takes only the short ones.
while (( $# )); do
    case $1 in
        --insecure) insecure=1 ;;
        --full) set_var build '"full"' ;;
        --no-desktop) set_var desktop false ;;
        --libreoffice) set_var libreoffice true ;;
        --gcloud) set_var gcloud true ;;
        --sound) set_var sound true ;;
        --bluetooth) set_var bluetooth true ;;
        --battery) set_var battery true ;;
        --ssh-no-password) set_var ssh_password_auth false ;;
        --lowercase-home) set_var lowercase_home_dirs true ;;
        --keep-shell) set_var login_shell_bash false ;;
        --beta) beta=1 ;;
        --timezone|--tools|--host)
            [[ $# -ge 2 ]] || usage
            case $1 in
                --timezone) set_var timezone "$(jstr "$2")" ;;
                --tools)
                    read -ra tools <<< "$2"
                    list=; for t in "${tools[@]}"; do list+=${list:+,}$(jstr "$t"); done
                    set_var extra_packages "[$list]" ;;
                --host) remotehost=$2 ;;
            esac
            shift ;;
        --) shift; ansibleargs=("$@"); break ;;
        --*) usage ;;
        *) args+=("$1") ;;
    esac
    shift
done
set -- "${args[@]}"
while getopts 'hdlgs:u:cbqak:K:r' flag; do
    case "${flag}" in
        d) skipcontainers=1 ;;
        l) skipautologin=1 ;;
        g) skipgithub=1 ;;
        s) sshuser=${OPTARG} ;;
        k) sshkeyurl=${OPTARG} ;;
        K) apikeyurl=${OPTARG} ;;
        c) skipdotfiles=1 ;;
        b) skipbinsploits=1 ;;
        a) installai=1 ;;
        r) installcrd=1 ;;
        q) verbose=0 ;;
        u) autologinuser=${OPTARG} ;;
        h) usage ;;
        *) usage ;;
    esac
done
: "${sshkeyurl:=$SSHKEYURL}"
: "${apikeyurl:=$APIKEY_URL}"
[[ " ${ansibleargs[*]} " =~ \ (--check|-C)\  ]] && dryrun=1

# Only this machine needs root: over SSH the playbook becomes root itself.
if [[ $EUID -ne 0 && ! $remotehost ]]; then
    warn "This script needs to be run as root." exitnow
fi

if ! grep -q '/usr/sbin' <<< "$PATH"; then
    debug "Changing PATH since it's missing /usr/sbin"
    export PATH='/usr/local/sbin:/usr/sbin:/sbin:/usr/local/bin:/usr/bin:/bin'
fi

scriptdir="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"

if [[ ! $remotehost && ! $dryrun ]]; then
    debug "Updating repos."
    apt_update
    debug "Updating installed packages.  This will take a while."
    apt_upgrade
fi

if ! command -v ansible-playbook >/dev/null || ! command -v git >/dev/null; then
    [[ $EUID -eq 0 ]] || warn "Ansible and git are needed here first: sudo apt install ansible git" exitnow
    debug "Installing Ansible and git."
    apt_update
    apt_install ansible git curl
fi

if ! [[ -f $scriptdir/site.yml ]]; then
    [[ $beta ]] || warn "There's no playbook beside this script. Run it with --beta to download the beta branch." exitnow
    scriptdir=$(mktemp -d -p /dev/shm)
    debug "Didn't detect the playbook.  Cloning the beta branch to a temp directory."
    git clone -q -b beta https://github.com/MeatBunny/kali-setup.git "$scriptdir" || warn "Error cloning the repo." exitnow
fi

if [[ $autologinuser ]]; then
    [[ $remotehost ]] || getent passwd "$autologinuser" >/dev/null || warn "User $autologinuser not detected." exitnow
elif [[ ! $remotehost ]]; then
    if getent passwd kali >/dev/null; then
        autologinuser=kali
    elif [[ $SUDO_USER && $SUDO_USER != root ]]; then
        autologinuser=$SUDO_USER
    else
        warn "No kali account and not run through sudo: name the account to set up with -u." exitnow
    fi
fi
[[ $autologinuser ]] && set_var main_user "$(jstr "$autologinuser")"

# Secrets are fetched here, so curl can prompt for a password, and handed to
# the playbook as files in a private temp directory.
secrets=$(mktemp -d)
trap 'rm -rf "$secrets"' EXIT
if [[ $sshkeyurl ]]; then
    debug "Pulling the SSH private key."
    keyfile=$secrets/$(basename "${sshkeyurl#*://}")
    pull_url "$sshkeyurl" "$keyfile" || warn "Error pulling SSH private key." exitnow
    pull_url "${sshkeyurl}.pub" "$keyfile.pub" 644 2>/dev/null
    set_var ssh_private_key_file "$(jstr "$keyfile")"
    set_var ssh_enable true
fi
if [[ $apikeyurl ]]; then
    [[ $skipdotfiles ]] && warn "API keys URL given but dotfiles are being skipped (-c)."
    debug "Pulling the API keys file."
    pull_url "$apikeyurl" "$secrets/api-keys" || warn "Error pulling API keys file." exitnow
    set_var api_keys_file "$(jstr "$secrets/api-keys")"
fi

[[ $skipcontainers ]] && set_var container_images '[]'
[[ $skipautologin ]] && set_var autologin false
[[ $skipgithub ]] && set_var opt_repos false
[[ $sshuser ]] && set_var github_keys_user "$(jstr "$sshuser")"
[[ $skipdotfiles ]] && set_var dotfiles false
[[ $skipbinsploits ]] && set_var bin_sploits false
[[ $installai ]] && set_var coding_agents true
[[ $installcrd ]] && set_var crd true

if [[ $remotehost ]]; then
    inventory=(-i "${remotehost#*@},")
    [[ $remotehost == *@* ]] && set_var ansible_user "$(jstr "${remotehost%@*}")"
    # This machine didn't upgrade the other one.
    set_var dist_upgrade true
else
    inventory=(-i "localhost," -c local)
fi

debug "Running the playbook."
json="{$(IFS=,; echo "${vars[*]}")}"
cd "$scriptdir" || exit 1
ANSIBLE_CONFIG=$scriptdir/ansible.cfg ansible-playbook "${inventory[@]}" -e "$json" "${ansibleargs[@]}" site.yml || warn "The playbook failed." exitnow

if [[ ! $remotehost && ! $dryrun && -f /var/run/reboot-required ]]; then
    warn "Looks like we need to reboot due to an update."
    read -rp "Reboot? [Y/n]"
    if [[ ${REPLY,,} =~ ^n ]]; then
        warn "Ok, if you say so ..."
    else
        reboot
    fi
fi
