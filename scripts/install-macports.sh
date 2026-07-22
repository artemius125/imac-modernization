#!/usr/bin/env bash
# MacPorts + legacy-support. Подробности: docs/04-macports.md

. "$(dirname "$0")/lib/common.sh"

PKG="$REPO_ROOT/payload/macports/MacPorts-2.12.5-10.6-SnowLeopard.pkg"
[ -s "$PKG" ] || die "нет пакета MacPorts — сначала scripts/fetch-payload.sh"

mac_ssh 'test -x /usr/bin/gcc' || die "нет компилятора — сначала scripts/install-xcode.sh"

info "проверяем, что бутстрап вообще возможен без TLS"
mac_ssh 'bash -s' <<'REMOTE'
  printf "  rsync.macports.org:873  "
  (echo > /dev/tcp/rsync.macports.org/873) 2>/dev/null && echo "достижим" || echo "НЕДОСТУПЕН"
  printf "  distfiles по HTTP       "
  /usr/bin/curl -sI --max-time 15 http://distfiles.macports.org/ | head -1
REMOTE

if mac_ssh 'test -x /opt/local/bin/port' 2>/dev/null; then
  ok "MacPorts уже стоит"
else
  info "передаём и ставим MacPorts"
  mac_ssh 'mkdir -p ~/payload/macports'
  mac_sync "$PKG" 'payload/macports/'
  mac_sudo "installer -pkg ~/payload/macports/$(basename "$PKG") -target /" | tail -1
fi

info "синхронизация дерева портов (по rsync, TLS не нужен)"
mac_ssh "echo '${MAC_PASS:-}' | sudo -S -v; \
  nohup sudo sh -c 'PATH=/opt/local/bin:/opt/local/sbin:\$PATH port -v selfupdate' \
  > /tmp/selfupdate.log 2>&1 < /dev/null & echo запущено"
mac_wait_port_idle
mac_ssh 'grep -E "ports tree has been updated|Total number of ports" /tmp/selfupdate.log | tail -2'

info "legacy-support (шимы современных вызовов для ядра 2009 года)"
mac_port legacy-support

# Установщик MacPorts может не создать ~/.profile — тогда в терминале ничего
# не найдётся. См. docs/08-грабли.md
info "настраиваем PATH"
mac_ssh 'grep -q "opt/local/bin" ~/.profile 2>/dev/null || cat >> ~/.profile <<"EOF"
# MacPorts: современный тулчейн идёт первым.
# Системные бинарники в /usr/bin остаются нетронутыми, доступны по полному пути.
export PATH=/opt/local/bin:/opt/local/sbin:$PATH
export MANPATH=/opt/local/share/man:$MANPATH
EOF
echo "  ~/.profile готов"'

mac_ssh 'bash -lc "port version"' | head -1
warn "уже открытые окна Терминала о новом PATH не узнают — нужно новое окно"
ok "MacPorts готов"
