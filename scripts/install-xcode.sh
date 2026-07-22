#!/usr/bin/env bash
# Xcode 3.2.6 — поштучно, без iOS SDK и без MobileDevice.
# Почему не целиком и какие тут грабли: docs/03-xcode.md

. "$(dirname "$0")/lib/common.sh"

DMG_LOCAL="$REPO_ROOT/payload/toolchain/xcode_3.2.6_and_ios_sdk_4.3.dmg"
[ -s "$DMG_LOCAL" ] || die "нет образа Xcode — сначала scripts/fetch-payload.sh"

if mac_ssh 'test -x /usr/bin/gcc && test -d /Developer/SDKs' 2>/dev/null; then
  ok "Xcode уже установлен, пропускаем"
  exit 0
fi

info "передаём образ (~4.1 ГБ, ≈20 мин — упирается в шифрование на старом CPU)"
mac_ssh 'mkdir -p ~/payload/toolchain'
mac_sync "$DMG_LOCAL" 'payload/toolchain/'

info "сверяем сумму на месте"
LOCAL_MD5=$(md5sum "$DMG_LOCAL" | cut -d' ' -f1)
REMOTE_MD5=$(mac_ssh "md5 -q ~/payload/toolchain/$(basename "$DMG_LOCAL")" | tr -d '\r')
[ "$LOCAL_MD5" = "$REMOTE_MD5" ] || die "образ доехал битым ($LOCAL_MD5 != $REMOTE_MD5)"
ok "md5 совпал"

info "монтируем"
mac_ssh "yes | PAGER=cat hdiutil attach -nobrowse -noverify ~/payload/toolchain/$(basename "$DMG_LOCAL") >/dev/null 2>&1 || true"
mac_ssh 'ls -d "/Volumes/Xcode and iOS SDK"' >/dev/null || die "образ не смонтировался"

# Только компилятор и заголовки. НЕ ставим:
#   MobileDevice.pkg   — откатит фреймворк iTunes на версию 2011 года
#   DeveloperTools.pkg — его payload насыпет в пользовательский /Applications
#   iPhoneSDK*, Dashcode, документацию — не нужны
info "ставим пакеты (11 шт., ~410 МБ)"
for p in DeveloperToolsSystemSupport VersionedDeveloperToolsSystemSupport \
         SystemScript RelocatableScript DeveloperToolsCLI \
         DevSDK MacOSX10.6 gcc4.2 llvm-gcc4.2 clang xcrun; do
  printf '  %-38s' "$p"
  mac_sudo "installer -pkg '/Volumes/Xcode and iOS SDK/Packages/$p.pkg' -target /" \
    | grep -q "successful" && echo "ок" || echo "СБОЙ"
done

# installer -target принимает только тома, поэтому пакеты, разложенные
# относительно /Developer, попадают в корень. Переносим. См. docs/03-xcode.md
if mac_ssh 'test -d /SDKs' 2>/dev/null; then
  info "SDK лёг в /SDKs — переносим в /Developer/SDKs"
  mac_sudo 'mkdir -p /Developer && mv /SDKs /Developer/SDKs'
fi

# xcodebuild лежит в DeveloperTools.pkg, который целиком ставить нельзя.
# Распаковываем payload напрямую в /Developer — это штатный формат пакета.
info "распаковываем /Developer (ради xcodebuild)"
mac_ssh 'rm -rf /tmp/dt && pkgutil --expand "/Volumes/Xcode and iOS SDK/Packages/DeveloperTools.pkg" /tmp/dt'
mac_sudo 'cd /Developer && gzip -dc /tmp/dt/Payload | cpio -idm --quiet'
mac_sudo 'xcode-select -switch /Developer'
mac_ssh 'rm -rf /tmp/dt'

info "проверка"
mac_ssh 'bash -s' <<'REMOTE'
echo "  gcc:        $(gcc --version 2>&1 | head -1)"
echo "  clang:      $(clang --version 2>&1 | head -1)"
echo "  xcodebuild: $(xcodebuild -version 2>&1 | head -1)"
printf '#include <stdio.h>\nint main(){printf("ok\\n");return 0;}\n' > /tmp/t.c
gcc -o /tmp/t /tmp/t.c && echo "  сборка:     $(file -b /tmp/t)"
gcc -isysroot /Developer/SDKs/MacOSX10.6.sdk -arch x86_64 -o /tmp/t2 /tmp/t.c \
  && echo "  сборка против SDK: ок"
rm -f /tmp/t /tmp/t2 /tmp/t.c
echo -n "  /Applications чист: "
[ -z "$(ls /Applications | grep -i xcode)" ] && echo "да" || echo "НЕТ — проверь!"
REMOTE

mac_ssh 'hdiutil detach "/Volumes/Xcode and iOS SDK" -quiet 2>/dev/null || true'
ok "Xcode готов"
