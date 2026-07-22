# 06 — git: GitHub и self-hosted Gitea

После установки тулчейна git работает, но есть одна обязательная настройка,
без которой SSH к GitHub молча не заведётся.

## Обязательно: указать git новый ssh

git берёт `ssh` из `PATH`, но многие обёртки и сам git при некоторых сборках
вызывают `/usr/bin/ssh` — то есть системный 5.2, который к GitHub не подключается.

```sh
git config --global core.sshCommand /opt/local/bin/ssh
```

Разница наглядна:

```sh
/opt/local/bin/ssh -T git@github.com
# → git@github.com: Permission denied (publickey).      ← рукопожатие прошло,
#                                                          не хватает только ключа

/usr/bin/ssh -T git@github.com
# → no matching mac found: client hmac-md5,hmac-sha1,...
#                          server hmac-sha2-512-etm@openssh.com,...
```

Второй случай — обрыв **до** аутентификации: договориться об алгоритмах не вышло.
Это и есть главный практический аргумент за обновление ssh-клиента: не безопасность,
а работоспособность.

## HTTPS работает сразу

```sh
git clone https://github.com/octocat/Hello-World.git
```

Ничего дополнительно настраивать не нужно — git собран с MacPorts-овыми
OpenSSL 3 и curl, сертификаты берутся из `curl-ca-bundle`.

## Ключ машины

```sh
ssh-keygen -t ed25519 -C "$(hostname -s)"
cat ~/.ssh/id_ed25519.pub      # добавить в GitHub / Gitea
```

## Identity

```sh
git config --global user.name  "имя"
git config --global user.email "почта"
```

Не задавать «на всякий случай», если на машине могут работать под разными
личностями — коммиты с чужим авторством потом неприятно переписывать.

## Gitea: типичные подводные камни

**Нестандартный пользователь SSH.** Gitea аутентифицирует git-операции по SSH под
пользователем, равным `RUN_USER` из `app.ini`. Если там не `git`, а, например,
`gitea` — обращаться надо `gitea@host:user/repo.git`. Клиент при несовпадении
отдаёт обычный `Permission denied (publickey)`, а настоящая причина видна только
в логе сервера:

```
[W] Invalid SSH username git - must use gitea for all git operations via ssh
```

**Верификация ключа ≠ доступ.** Значок «проверен» в веб-интерфейсе Gitea — это
доказательство владения ключом для подписи коммитов. К аутентификации git-операций
он отношения не имеет, и его наличие ничего не гарантирует.

**Сетевая достижимость.** Прежде чем чинить SSH, стоит проверить, что сервер вообще
виден. Если Gitea в другой подсети или за VPN, старый Mac туда может не попасть:
современные VPN-клиенты (WireGuard, xray, sing-box) написаны на Go, а Go не
поддерживает macOS 10.6 больше десяти лет. Варианты — статический маршрут через
машину, которая в VPN, либо SSH-туннель до неё.
