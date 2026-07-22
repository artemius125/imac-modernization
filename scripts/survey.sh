#!/usr/bin/env bash
# Снять профиль машины. Ничего не меняет — только читает.
# Подробнее о том, что здесь важно: docs/01-диагностика.md

. "$(dirname "$0")/lib/common.sh"

info "Профиль $MAC_USER@$MAC_HOST"

mac_ssh 'bash -s' <<'REMOTE'
echo "=== Система ==="
sw_vers
echo "ядро: $(uname -m)   (i386 при 64-битном железе — норма для 10.6)"
uptime

echo
echo "=== Железо ==="
system_profiler SPHardwareDataType 2>/dev/null \
  | egrep "Model Identifier|Processor Name|Processor Speed|Total Number Of Cores|Memory"
df -h / | tail -1

echo
echo "=== Свободные слоты памяти ==="
system_profiler SPMemoryDataType 2>/dev/null | egrep "BANK|Size" | paste - - | head -8

echo
echo "=== Криптография (главная проблема) ==="
echo "openssl: $(/usr/bin/openssl version)"
echo "curl:    $(/usr/bin/curl --version | head -1)"
echo "ssh:     $(/usr/bin/ssh -V 2>&1)"
echo -n "корней в системном сторе: "
security find-certificate -a /System/Library/Keychains/SystemRootCertificates.keychain 2>/dev/null | grep -c "alis"
echo -n "ISRG Root X1 (корень Let's Encrypt): "
security find-certificate -a -c "ISRG Root X1" /System/Library/Keychains/SystemRootCertificates.keychain >/dev/null 2>&1 \
  && echo "есть" || echo "ОТСУТСТВУЕТ"

echo
echo "=== Дотягивается ли до современного веба ==="
for u in https://www.google.com https://github.com https://letsencrypt.org; do
  printf "  %-28s " "$u"
  /usr/bin/curl -s -o /dev/null -w "HTTP %{http_code}\n" --max-time 15 "$u" 2>&1 | tail -1
done

echo
echo "=== Тулчейн ==="
for c in gcc clang make git python3 port; do
  printf "  %-8s %s\n" "$c" "$(command -v $c 2>/dev/null || echo '—')"
done
for d in /Developer /opt/local /usr/local; do
  printf "  %-12s %s\n" "$d" "$([ -d $d ] && echo есть || echo нет)"
done

echo
echo "=== Сеть ==="
for i in en0 en1; do
  printf "  %-4s %s\n" "$i" "$(ifconfig $i 2>/dev/null | awk '/status:/{print $2}')"
done
echo "  (если en0 inactive — Wi-Fi единственный канал, см. docs/08-грабли.md)"
netstat -an 2>/dev/null | awk '/LISTEN/ && /\*\./ {print $4}' | sort -u | head -10

echo
echo "=== Wi-Fi ==="
system_profiler SPAirPortDataType 2>/dev/null \
  | egrep "Supported PHY|Supported Channels|Country Code|Locale" | head -6
REMOTE

ok "готово"
