#!/usr/bin/env bash
set -euo pipefail
version=v1.9.8
sha256=40c82311bf65349bcb2381ac29c7325e2c6c15d2015dc02007ba96dc9a3ebd2f
url="https://github.com/sotavpn/sotavpn-app/releases/download/$version/sota-connect-linux-x64.rpm"
dir=$(mktemp -d)
rpm_file="$dir/sota-connect.rpm"
trap 'rm -f "$rpm_file"; rmdir "$dir"' EXIT
curl --fail --location --silent --show-error --retry 3 --max-time 300 --proto '=https' "$url" -o "$rpm_file"
printf '%s  %s\n' "$sha256" "$rpm_file" | sha256sum --check -
dnf5 -y install "$rpm_file"
# The RPM creates the group only in /etc/group. On bootc upgrades /etc can
# already have local changes, so also declare the group for systemd-sysusers.
printf 'g sota-connect -\n' > /usr/lib/sysusers.d/sota-connect.conf
getent group sota-connect >/dev/null
test -x /usr/bin/sotavpn
test -f /usr/share/applications/org.interhive.sota.connect.desktop
test -x /usr/libexec/sota-connect/kittend
test -f /usr/lib/systemd/system/sota-connect.service
/lib64/ld-linux-x86-64.so.2 --list /usr/lib/sota-connect/sotavpn >/dev/null
