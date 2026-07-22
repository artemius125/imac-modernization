#!/usr/bin/env bash
# Современная криптография и тулчейн. Подробности: docs/04-macports.md
# Почти всё приезжает готовыми бинарниками — компиляции почти не будет.

. "$(dirname "$0")/lib/common.sh"

mac_ssh 'test -x /opt/local/bin/port' || die "нет MacPorts — сначала scripts/install-macports.sh"

info "openssl3 + curl (тут машина и получает TLS 1.3)"
mac_port openssl3 curl curl-ca-bundle

info "openssh, python312, git"
mac_port openssh python312 git

# python312 НЕ тянет pip за собой — это отдельный порт. См. docs/08-грабли.md
info "pip"
mac_port py312-pip
mac_sudo 'PATH=/opt/local/bin:$PATH port select --set pip pip312' | tail -1

info "настраиваем git"
mac_ssh 'bash -lc "
  git config --global core.sshCommand /opt/local/bin/ssh
  test -f ~/.ssh/id_ed25519 || ssh-keygen -t ed25519 -N \"\" -C \"\$(hostname -s)\" -f ~/.ssh/id_ed25519 >/dev/null 2>&1
  echo \"  ключ машины: \$(cat ~/.ssh/id_ed25519.pub)\"
"'
warn "user.name/user.email намеренно не заданы — задай сам, чтобы не подписаться чужим именем"

info "путь для программ, поставленных через pip install --user"
mac_ssh 'grep -q "Library/Python" ~/.profile 2>/dev/null || cat >> ~/.profile <<"EOF"

# Скрипты пакетов, поставленных через `pip install --user`.
export PATH="$HOME/Library/Python/3.12/bin:$PATH"
EOF
echo "  ок"'

echo
info "ПРОВЕРКА"
mac_ssh 'bash -lc "
echo \"  openssl: \$(openssl version)\"
echo \"  curl:    \$(curl --version | head -1 | cut -c1-60)\"
echo \"  ssh:     \$(ssh -V 2>&1)\"
echo \"  python:  \$(python3.12 -V)\"
echo \"  pip:     \$(pip --version | cut -c1-40)\"
echo \"  git:     \$(git --version)\"
echo
echo \"  Современный веб (verify=0 значит цепочка проверена):\"
for u in https://www.google.com https://github.com https://letsencrypt.org; do
  printf \"    %-26s \" \$u
  curl -s -o /dev/null -w \"HTTP %{http_code}  verify=%{ssl_verify_result}\n\" --max-time 25 \$u
done
echo
echo -n \"  Версия протокола с github: \"
echo | openssl s_client -connect github.com:443 -brief 2>&1 | grep -i \"protocol version\" | head -1
"'

ok "тулчейн готов"
warn "для терминала на самой машине нужно новое окно — ~/.profile читается при запуске оболочки"
