#!/usr/bin/env bash
# Браузер на движке UXP — со своим NSS, в обход системного TLS.
# Почему не чиним Safari: docs/05-браузер.md

. "$(dirname "$0")/lib/common.sh"

ZIP=$(ls "$REPO_ROOT"/payload/browser/*.zip 2>/dev/null | head -1)
[ -n "$ZIP" ] || die "нет архива браузера в payload/browser — см. payload/README.md"

info "передаём $(basename "$ZIP")"
mac_ssh 'mkdir -p ~/payload/browser'
mac_sync "$ZIP" 'payload/browser/'

info "распаковываем"
mac_ssh "rm -rf /tmp/br && mkdir -p /tmp/br && cd /tmp/br && unzip -q ~/payload/browser/$(basename "$ZIP")"

APP=$(mac_ssh 'find /tmp/br -maxdepth 3 -name "*.app" | head -1' | tr -d '\r')
[ -n "$APP" ] || die "в архиве нет .app"
NAME=$(basename "$APP")

# Проверяем, что сборка действительно для 10.6 и несёт свой libc++ —
# без него на Snow Leopard она просто не запустится.
info "проверяем совместимость"
mac_ssh "bash -s" <<REMOTE
  echo "  приложение:  $NAME"
  echo "  min system:  \$(defaults read '$APP/Contents/Info' LSMinimumSystemVersion 2>/dev/null)"
  echo -n "  свой libc++: "
  otool -L "$APP/Contents/MacOS/"* 2>/dev/null | grep -q "libc++.1.dylib" && echo "да" || echo "нет — может не запуститься"
REMOTE

MIN=$(mac_ssh "defaults read '$APP/Contents/Info' LSMinimumSystemVersion 2>/dev/null" | tr -d '\r')
case "$MIN" in
  10.[0-6]*) ;;
  *) warn "сборка заявляет минимум $MIN — на 10.6 может не пойти" ;;
esac

info "ставим в /Applications"
mac_sudo "rm -rf '/Applications/$NAME' && cp -R '$APP' /Applications/ && chown -R root:admin '/Applications/$NAME'"
mac_ssh "rm -rf /tmp/br"

mac_ssh "ls -ld '/Applications/$NAME' && du -sm '/Applications/$NAME'"
ok "браузер установлен — запускать из Программ, как обычное приложение"
