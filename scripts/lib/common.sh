#!/usr/bin/env bash
# Общая обвязка: подключение к старому Маку с современного Linux.
# Подключать из скриптов: . "$(dirname "$0")/lib/common.sh"

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SSH_DIR="$REPO_ROOT/ssh"
CONF="$REPO_ROOT/machines.conf"

die() { printf '\033[31mОшибка:\033[0m %s\n' "$*" >&2; exit 1; }
info() { printf '\033[36m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[32m  ✓\033[0m %s\n' "$*"; }
warn() { printf '\033[33m  !\033[0m %s\n' "$*"; }

[ -f "$CONF" ] || die "нет $CONF — скопируй inventory/machines.conf.example и заполни"
# shellcheck disable=SC1090
. "$CONF"

: "${MAC_HOST:?не задан MAC_HOST в machines.conf}"
: "${MAC_USER:?не задан MAC_USER в machines.conf}"
: "${MAC_PORT:=22}"

command -v sshpass >/dev/null || die "нужен sshpass (dnf install sshpass)"

# --- Генерация конфигов под конкретную машину -------------------------------
# Оба файла в .gitignore: содержат адреса и абсолютные пути этой установки.

_gen_configs() {
  sed -e "s|@HOST@|$MAC_HOST|g" \
      -e "s|@USER@|$MAC_USER|g" \
      -e "s|@PORT@|$MAC_PORT|g" \
      -e "s|@KNOWN_HOSTS@|$SSH_DIR/known_hosts|g" \
      "$SSH_DIR/ssh_host.conf.example" > "$SSH_DIR/ssh_host.conf"

  # Локальная политика OpenSSL с разрешённым SHA-1 — только для этих процессов,
  # системная crypto-policies не трогается. См. docs/02-подключение-с-linux.md
  if [ ! -f "$SSH_DIR/legacy-policy.config" ]; then
    if [ -f /etc/crypto-policies/back-ends/opensslcnf.config ]; then
      sed 's/^rh-allow-sha1-signatures = no/rh-allow-sha1-signatures = yes/' \
        /etc/crypto-policies/back-ends/opensslcnf.config > "$SSH_DIR/legacy-policy.config"
    else
      : > "$SSH_DIR/legacy-policy.config"   # не Fedora/RHEL — политика ни при чём
    fi
  fi

  if [ -f /etc/pki/tls/openssl.cnf ]; then
    sed "s|^\.include.*opensslcnf.config|.include = $SSH_DIR/legacy-policy.config|;
         s|^\.include = /etc/crypto-policies.*|.include = $SSH_DIR/legacy-policy.config|" \
      /etc/pki/tls/openssl.cnf > "$SSH_DIR/openssl_legacy.cnf"
  fi

  touch "$SSH_DIR/known_hosts"
}
_gen_configs

_openssl_env() {
  [ -f "$SSH_DIR/openssl_legacy.cnf" ] && echo "OPENSSL_CONF=$SSH_DIR/openssl_legacy.cnf"
}

# --- Основные помощники -----------------------------------------------------

# mac_ssh 'команда'  — выполнить на Маке от обычного пользователя
mac_ssh() {
  env $(_openssl_env) sshpass -p "${MAC_PASS:-}" \
    ssh -F "$SSH_DIR/ssh_host.conf" oldmac "$@"
}

# mac_sudo 'команда' — то же от root (пароль отдаётся sudo через stdin)
mac_sudo() {
  mac_ssh "echo '${MAC_PASS:-}' | sudo -S sh -c $(printf '%q' "$*") 2>&1 | grep -v '^Password:' || true"
}

# mac_put локальный удалённый — передать файл (scp с 10.6 виснет, см. docs/08)
mac_put() {
  mac_ssh "cat > $(printf '%q' "$2")" < "$1"
}

# mac_sync локальный_каталог удалённый — rsync с докачкой
mac_sync() {
  env $(_openssl_env) sshpass -p "${MAC_PASS:-}" \
    rsync -a --partial -e "ssh -F $SSH_DIR/ssh_host.conf" "$1" "oldmac:$2"
}

# mac_wait_port_idle — дождаться, пока отвяжется фоновый port install
mac_wait_port_idle() {
  local waited=0
  while mac_ssh 'ps ax -o command | grep -q "[t]clsh8.6 /opt/local/bin/port"' 2>/dev/null; do
    sleep 30; waited=$((waited + 30))
    printf '\r  ждём MacPorts: %d мин' $((waited / 60))
  done
  [ "$waited" -gt 0 ] && echo
  return 0
}

# mac_port 'порты...' — установка портов фоном на самой машине, с ожиданием.
# Длинная SSH-команда обрывается по таймауту, поэтому отвязываем — см. docs/08.
mac_port() {
  local log="/tmp/port-$$.log"
  mac_ssh "echo '${MAC_PASS:-}' | sudo -S -v; \
    nohup sudo sh -c 'PATH=/opt/local/bin:/opt/local/sbin:\$PATH port -N install $*' \
    > $log 2>&1 < /dev/null & echo запущено"
  mac_wait_port_idle
  mac_ssh "egrep -i '^Error|Failed' $log | head -5" || true
}

export PATH_MACPORTS='export PATH=/opt/local/bin:/opt/local/sbin:$PATH'
