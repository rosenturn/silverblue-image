#!/usr/bin/env bash
# Repackage the upstream x86_64 Qt installer without running its interactive
# setup, sudo hooks or post-install commands against the build container.
set -euo pipefail
umask 022

version=5.1.1.10
sha256=37046d9eb3188d69d18b038e12a38b1d32dfe090a2b5721dc702f0e26cd97026
url="https://github.com/amnezia-vpn/amnezia-client/releases/download/$version/AmneziaVPN_${version}_linux_x64.run"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
installer="${AMNEZIA_INSTALLER:-$tmp/AmneziaVPN.run}"
if [[ -z ${AMNEZIA_INSTALLER:-} ]]; then
    curl --fail --location --silent --show-error --retry 3 --max-time 600 \
        --proto '=https' "$url" -o "$installer"
fi
printf '%s  %s\n' "$sha256" "$installer" | sha256sum --check -

# Qt Installer Framework embeds independent 7z archives after the ELF stub.
# The stub itself also contains the magic bytes, so verify each start header.
python3 - "$installer" "$tmp" <<'PY'
from pathlib import Path
import re
import struct
import sys
import zlib

data = Path(sys.argv[1]).read_bytes()
parts = 0
for match in re.finditer(b"7z\xbc\xaf\x27\x1c", data):
    pos = match.start()
    crc, offset, size, _ = struct.unpack_from("<IQQI", data, pos + 8)
    if zlib.crc32(data[pos + 12:pos + 32]) != crc:
        continue
    end = pos + 32 + offset + size
    if end > len(data):
        sys.exit("Truncated AmneziaVPN payload")
    Path(sys.argv[2], f"{parts}.7z").write_bytes(data[pos:end])
    parts += 1
if parts != 6:
    sys.exit(f"Unexpected AmneziaVPN installer layout ({parts} archives)")
PY

payload="$tmp/payload"
for archive in "$tmp"/*.7z; do
    7z x -y -bso0 -o"$payload" "$archive"
done

# /opt and /usr/local are mutable on Silverblue. Keep binaries and their relative
# Qt paths together under /usr, with only logs and user settings outside it.
usr="${DESTDIR:-}/usr"
app="$usr/lib/AmneziaVPN"
install -d "$app" "$usr/bin" "$usr/lib/systemd/system"
cp -a "$payload"/{bin,lib,plugins,qml,translations} "$app/"
for binary in AmneziaVPN AmneziaVPN-service amneziawg-go openvpn tun2socks update-resolv-conf.sh; do
    test -x "$app/bin/$binary"
done
test -f "$app/lib/libQt6Core.so.6"
test -f "$app/plugins/platforms/libqxcb.so"

install -Dm644 "$payload/AmneziaVPN.desktop" "$usr/share/applications/AmneziaVPN.desktop"
install -Dm644 "$payload/AmneziaVPN.png" "$usr/share/pixmaps/AmneziaVPN.png"
cat > "$usr/bin/AmneziaVPN" <<'SH'
#!/bin/sh
# Keep system Qt plugin paths out of the bundled Qt runtime.
unset QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH QT_QPA_PLATFORMTHEME
export QT_QPA_PLATFORM=xcb
exec /usr/lib/AmneziaVPN/bin/AmneziaVPN "$@"
SH
chmod 755 "$usr/bin/AmneziaVPN"

unit="$usr/lib/systemd/system/AmneziaVPN.service"
sed -e 's|^ExecStart=/opt/AmneziaVPN/|ExecStart=/usr/lib/AmneziaVPN/|' \
    -e '/^\[Service\]$/a LogsDirectory=AmneziaVPN' \
    "$payload/AmneziaVPN.service" > "$unit"
grep -Fxq 'ExecStart=/usr/lib/AmneziaVPN/bin/AmneziaVPN-service' "$unit"

# Fail the image build if a new base is missing a library required at startup.
for file in bin/AmneziaVPN bin/AmneziaVPN-service bin/openvpn plugins/platforms/libqxcb.so; do
    /lib64/ld-linux-x86-64.so.2 --list "$app/$file" >/dev/null
done
