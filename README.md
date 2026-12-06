# kali-setup

Setup script that turns a **minimal** Kali (rolling) install into a configured workstation: extra tools, an Xfce desktop and sensible configs.
`setup.sh` installs Ansible, upgrades the machine, turns its flags into settings and runs the playbook (`site.yml`). Every step is safe to re-run; a second run changes nothing it already did.

It is written for a Kali installed without a desktop (the installer's minimal choice, or `kali-linux-core`).
On an image that already has Kali's own Xfce desktop, every X session reads this desktop's defaults first, and an account with Xfce settings of its own keeps them, so you will see only part of what is described below.

## Running it

```sh
git clone -b beta https://github.com/MeatBunny/kali-setup.git
sudo kali-setup/setup.sh [flags]
```

A copy of `setup.sh` on its own (no playbook beside it) clones the repository to a temp directory first when run with `--beta`.

To set up another Kali machine over SSH instead, run it from any Debian-family machine with Ansible (`sudo apt install ansible git`):

```sh
./setup.sh --host kali@192.0.2.10 -- -K
```

`-K` asks for the sudo password on the target. A stock Kali has sshd turned off: turn it on there first with `sudo systemctl enable --now ssh`.

Everything after `--` goes to `ansible-playbook`. A dry run shows what would change and changes nothing (it also skips the upgrade):

```sh
sudo ./setup.sh -- --check --diff
```

## What it does

1. Upgrades every package (and offers a reboot when the upgrade asks for one).
1. Installs a base set of command-line and development packages, `gh` from GitHub's repository and Node.js from NodeSource.
1. Installs Xfce on X11 with a login screen (`--no-desktop` leaves it out):
   - One taskbar along the bottom in Windows order; Windows hot keys (Win opens the menu, Win+arrows tile, Win+L locks, Win+V clipboard history, Win+Shift+S screenshot).
   - No compositor or animations, a plain grey background, the Greybird theme and Papirus icons.
   - The account logs in automatically (`-l` turns that off); the screen blanks after two idle hours and never locks by itself.
   - Google Chrome (the default browser), Firefox ESR with [Betterfox](https://github.com/yokoffing/Betterfox)'s preferences, a locked policy and five add-ons, Terminator, Typora and Obsidian (a Flatpak, updated daily).
1. Optionally (`-r`) installs Chrome Remote Desktop and masks lightdm, so the desktop exists only inside CRD. Activation is by hand; the run prints the steps.
1. Clones Github repositories to `/opt`, Exploit Database's binary exploits to `/opt/bin-sploits`, and pulls podman container images for the account.
1. With Metasploit installed (`--tools`), sets up its database and starts PostgreSQL at boot.
1. Sets up dotfiles for root and the account: modular `~/.bashrc.d` snippets (with a private, mode-600 `15-api-keys.sh` for secrets), plus vim, tmux, terminator, ssh and git configs.
1. Optionally pulls a SSH private key (plus its `.pub` if present) and an API keys file for `~/.bashrc.d` from HTTP(S) URLs with optional basic auth (`-k`/`-K`, `--insecure`; env: `SSHKEYURL`/`APIKEY_URL`).
1. Optionally installs AI tooling with `-a`: Claude Code and opencode (the latest release, on every run) for the account, litellm in `/opt/litellm` (the latest release on every run, or `litellm_version` when set).
1. Passwordless sudo for the sudo group, bash instead of zsh as the login shell (`--keep-shell` keeps zsh), no system beep, `update-system.sh` in `/usr/local/sbin`.
1. On VMware, installs open-vm-tools and helpers to mount the shared folders, and mounts them under `/mnt/hgfs` at boot.
1. Allows some binaries (Python, Ruby, netcat, nmap) to open raw sockets and privileged ports, to cut down on the number of times sudo is needed.
   Binaries with these capabilities ignore `LD_PRELOAD`, so proxychains and torsocks don't proxy them (Python and Ruby scripts included).

Kali's tool sets are not installed unless named: `--tools "kali-linux-headless"` (or `kali-linux-default`, `kali-linux-large`, `kali-tools-<category>`, single packages).

## Flags

Run `setup.sh -h` for the full list.

| Flag | What it does |
|---|---|
| `-u USER` | The account to set up. Default: `kali` if present, else the account that ran `sudo`. Over SSH: the account logged in as. |
| `-d`, `-g`, `-b` | Skip the container images, the `/opt` repositories, the binary exploits. |
| `-l`, `-c` | No automatic login; don't touch the dotfiles. |
| `-s USER` | Authorize `https://github.com/USER.keys` for root and the account, and turn sshd on. |
| `-k URL`, `-K URL`, `--insecure` | Pull a private SSH key, an API keys file. |
| `-a`, `-r`, `-q` | AI tooling; Chrome Remote Desktop; no debug messages. |
| `--full` | About 100 more packages for virtualization (libvirt, QEMU, virt-manager), development, file analysis and networking, plus VS Code, PowerShell, rclone and MarkText. |
| `--tools "PKG ..."` | Kali tool sets or packages. |
| `--no-desktop`, `--libreoffice`, `--gcloud` | No desktop; LibreOffice; the Google Cloud CLI. |
| `--sound`, `--bluetooth`, `--battery` | PipeWire and a volume icon; BlueZ and Blueman; a battery meter. |
| `--timezone ZONE` | Set the timezone, such as `America/New_York`. |
| `--ssh-no-password` | sshd takes keys only. Make sure a key login works first (`-s` in an earlier run). |
| `--lowercase-home` | `~/downloads` instead of `~/Downloads`, and so on. Existing folders are renamed and left as symlinks. |
| `--keep-shell` | Keep zsh as the login shell. |
| `--host [USER@]HOST` | Set up another machine over SSH. |
| `--beta` | Download the beta branch when the script runs without its playbook. |

Every setting, with its default, is in `group_vars/all.yml`; anything there can be set for one run with `-- -e '{"name": value}'`.

## Things to know

- **Log out and in again** after the first run, so the session picks up the desktop defaults and new groups.
- **The desktop turns on `apparmor.service`.** Kali leaves it off, and without the profiles it loads, the login screen's greeter crashes.
- **Third-party sources.** It adds apt repositories from GitHub, NodeSource and Typora (and Google and Microsoft where you ask for them), installs Chrome and rclone from their vendors' packages, and runs the installers of Claude Code and opencode. Typora is installed, not licensed.

## Layout

- `setup.sh`: the entry point.
- `site.yml`, `group_vars/all.yml`: the playbook and every setting.
- `roles/`: `base` (upgrade, sudo, shells, sshd), `packages`, `desktop`, `apps`, `crd`, `user` (SSH keys, home folders), `dotfiles`, `tools` (`/opt`, Metasploit, capabilities, containers), `vmware`, `coding_agents`.
- `configs/`: the dotfiles and helper scripts the roles install.

Betterfox is pinned per Firefox ESR line in `roles/apps/files/firefox/upstream/`. When Kali moves to the next ESR, run `roles/apps/files/firefox/update-betterfox.sh` on a Kali machine and review the diff.

To check a change: `ansible-playbook -i localhost, site.yml --syntax-check`, `ansible-lint`, `yamllint .`, `shellcheck setup.sh`, then run it twice against a test VM; the second run must change nothing.

## License

MIT, see `LICENSE`. Betterfox's files in `roles/apps/files/firefox/upstream/` are under Betterfox's own MIT license in that directory.
