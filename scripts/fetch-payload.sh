#!/usr/bin/env bash
# Скачать дистрибутивы на эту (современную) машину и сверить суммы.
# В git они не хранятся — ~4.3 ГБ, часть проприетарная. См. payload/README.md

. "$(dirname "$0")/lib/common.sh"

P="$REPO_ROOT/payload"
mkdir -p "$P"/{toolchain,macports,browser,certs}

get() { # get <файл> <url>
  if [ -s "$1" ]; then ok "уже есть: $(basename "$1")"; return; fi
  info "качаем $(basename "$1")"
  curl -fL --progress-bar -o "$1.part" "$2" && mv "$1.part" "$1"
}

get "$P/macports/MacPorts-2.12.5-10.6-SnowLeopard.pkg" \
    "https://distfiles.macports.org/MacPorts/MacPorts-2.12.5-10.6-SnowLeopard.pkg"

get "$P/macports/MacPorts-2.12.5.tar.bz2" \
    "https://distfiles.macports.org/MacPorts/MacPorts-2.12.5.tar.bz2"

get "$P/certs/cacert.pem" "https://curl.se/ca/cacert.pem"

# Xcode 3.2.6 — Apple его больше не раздаёт. Зеркало Internet Archive.
get "$P/toolchain/xcode_3.2.6_and_ios_sdk_4.3.dmg" \
    "https://archive.org/download/xcode_3.2.6_and_ios_sdk_4.3/xcode_3.2.6_and_ios_sdk_4.3.dmg"

# Браузер: ссылка меняется от релиза к релизу, качать вручную.
if [ ! -s "$P/browser"/*.zip ] 2>/dev/null; then
  warn "браузер не скачан — см. payload/README.md, ссылка обновляется вручную"
fi

info "сверка сумм"
if [ -f "$P/CHECKSUMS.md" ]; then
  ( cd "$P" && grep -E '^[0-9a-f]{64}  ' CHECKSUMS.md | sha256sum -c - 2>&1 | sed 's/^/  /' ) || \
    warn "часть сумм не сошлась — проверь вручную"
fi

# У Xcode Apple не публикует сумм; максимум — целостность самого образа.
DMG="$P/toolchain/xcode_3.2.6_and_ios_sdk_4.3.dmg"
if [ -s "$DMG" ]; then
  if tail -c 512 "$DMG" | od -c | grep -q koly; then
    ok "DMG: трейлер koly на месте, образ не бит"
  else
    warn "DMG: трейлера koly нет — образ повреждён или недокачан"
  fi
  echo "  md5: $(md5sum "$DMG" | cut -d' ' -f1)  (сверить с payload/CHECKSUMS.md)"
fi

du -sh "$P"
