#!/bin/bash
# Packs the finished Linux build into dist: an archive that runs from any
# folder, and a package for Debian, Ubuntu and Mint.
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(sed -n 's/^version: \([0-9.]*\).*/\1/p' pubspec.yaml)
bundle=build/linux/x64/release/bundle
name=project-vortexq8
work=build/package
rm -rf "$work"
mkdir -p "$work" dist

cp -r "$bundle" "$work/$name"
cp LICENSE "$work/$name/"
# The build has some libraries twice, such as libllama.so and libllama.so.0
for library in "$work/$name"/lib/*.so.0; do
  if cmp -s "$library" "${library%.0}"; then
    ln -sf "$(basename "${library%.0}")" "$library"
  fi
done
tar -C "$work" --owner=0 --group=0 -czf dist/Project-VortexQ8-Linux.tar.gz "$name"

root=$work/deb
share=$root/usr/share
mkdir -p "$root/DEBIAN" "$root/opt" "$root/usr/bin" "$share/applications" \
  "$share/icons/hicolor/256x256/apps" "$share/doc/$name"
mv "$work/$name" "$root/opt/$name"
ln -s "/opt/$name/project_vortexq8" "$root/usr/bin/$name"
cp LICENSE "$share/doc/$name/copyright"
cp assets/icon.png "$share/icons/hicolor/256x256/apps/com.vortexq8.app.png"
cat > "$share/applications/com.vortexq8.app.desktop" <<END
[Desktop Entry]
Type=Application
Name=Project VortexQ8
Comment=Private, uncensored AI that runs on your own device
Exec=$name
Icon=com.vortexq8.app
Terminal=false
Categories=Utility;Development;
Keywords=AI;chat;LLM;GGUF;
END
cat > "$root/DEBIAN/control" <<END
Package: $name
Version: $version
Architecture: amd64
Maintainer: VortexQ8 <286790035+vortexq89@users.noreply.github.com>
Installed-Size: $(du -sk "$root/opt" | cut -f1)
Depends: libc6 (>= 2.38), libstdc++6 (>= 13), libgomp1,
 libgtk-3-0t64 | libgtk-3-0, libegl1, libgl1, libgles2
Recommends: zenity | kdialog, libvulkan1
Section: utils
Priority: optional
Homepage: https://github.com/vortexq89/Project-VortexQ8
Description: Private, uncensored AI that runs on your own device
 Chats with open models in the GGUF format, without an account or a cloud.
 It reads files, looks things up in a knowledge library, and serves the
 models to other programs through an API like the one of OpenAI.
END
chmod -R u=rwX,go=rX "$root"
dpkg-deb --root-owner-group --build "$root" dist/Project-VortexQ8-Linux.deb
