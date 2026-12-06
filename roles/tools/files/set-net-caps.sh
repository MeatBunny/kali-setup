#!/bin/bash
# Gives Python, Ruby, ncat, netcat and nmap binaries raw sockets and low
# ports (cap_net_raw, cap_net_bind_service) for every user. Prints each file
# it changed; a package upgrade replaces the binary and drops them again.
# A binary with file capabilities runs in secure mode, where the dynamic
# loader ignores LD_PRELOAD: proxychains and torsocks don't proxy these
# (use sudo or a copy of the interpreter without the caps for that).
set -u
want=cap_net_bind_service,cap_net_raw=eip
find /usr/bin /usr/sbin -regextype egrep -type f -iregex '.*(python|ruby|/ncat|nc.traditional|nmap).*' |
while read -r f; do
    [[ $(head -c4 "$f") == $'\x7fELF' ]] || continue
    [[ $(getcap "$f") == *"$want"* ]] && continue
    setcap "$want" "$f" && echo "$f"
done
