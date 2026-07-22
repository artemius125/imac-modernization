# 02 — Как подключиться к 10.6 с современного Linux

Первая же попытка упирается в то, что **современный OpenSSH намеренно не умеет
разговаривать с 2009 годом**. Преград две, и они на разных уровнях — лечится
каждая отдельно.

Готовые файлы: `ssh/ssh_host.conf.example`, `ssh/openssl_legacy.cnf.example`,
`ssh/legacy-policy.config`.

## Преграда 1: алгоритмы отключены в SSH

```
Unable to negotiate with 192.168.1.10 port 22: no matching host key type found.
Their offer: ssh-rsa,ssh-dss
```

Лечится включением старых алгоритмов **точечно для одного хоста**, через `+`
(добавить к списку, а не заменить его):

```sshconfig
Host oldmac
  HostName 192.168.1.10
  User artem
  HostKeyAlgorithms +ssh-rsa
  PubkeyAcceptedAlgorithms +ssh-rsa
  KexAlgorithms +diffie-hellman-group-exchange-sha1,diffie-hellman-group14-sha1,diffie-hellman-group1-sha1
  Ciphers +aes128-cbc,3des-cbc,aes256-cbc
  MACs +hmac-sha1,hmac-md5
  RequiredRSASize 1024
  PubkeyAuthentication no
  PreferredAuthentications password,keyboard-interactive
```

> **Грабли.** Писать `+ssh-rsa,ssh-dss` **нельзя**. В OpenSSH 10 поддержка `ssh-dss`
> вырезана полностью, и упоминание её в конфиге — не предупреждение, а фатальная
> ошибка разбора: `Bad key types` и `terminating, 2 bad configuration options`.
> Только `+ssh-rsa`.

`RequiredRSASize 1024` нужен потому, что ключ хоста 2009 года короче нынешнего
минимума в 2048 бит.

## Преграда 2: SHA-1 запрещён ниже, в OpenSSL

Даже с правильным ssh-конфигом соединение падает:

```
ssh_dispatch_run_fatal: Connection to 192.168.1.10 port 22: error in libcrypto
```

Это уже **не SSH**. В Fedora/RHEL общесистемная политика (`crypto-policies`)
запрещает подписи SHA-1 на уровне самой библиотеки, и ssh тут бессилен.

Соблазн — выполнить `update-crypto-policies --set LEGACY`. **Не надо:** это
ослабляет криптографию на всей машине ради одного соединения, и потом об этом
легко забыть.

Правильно — своя копия конфига OpenSSL, действующая только на один процесс:

```sh
# 1. копия политики с разрешённым SHA-1
cp /etc/crypto-policies/back-ends/opensslcnf.config ssh/legacy-policy.config
sed -i 's/^rh-allow-sha1-signatures = no/rh-allow-sha1-signatures = yes/' ssh/legacy-policy.config

# 2. копия openssl.cnf, ссылающаяся на неё
cp /etc/pki/tls/openssl.cnf ssh/openssl_legacy.cnf
# в строке с `.include` заменить путь на абсолютный путь к legacy-policy.config
```

Дальше — переменной окружения, ровно на одну команду:

```sh
OPENSSL_CONF=$PWD/ssh/openssl_legacy.cnf \
  ssh -F ssh/ssh_host.conf oldmac
```

Ничего откатывать не требуется: системная политика не тронута.

## Передача файлов: scp зависает

`scp` из современного OpenSSH работает поверх SFTP, а штатный sshd 10.6 эту
подсистему не отдаёт — команда просто **виснет без сообщения об ошибке**.

Работающие варианты:

```sh
# поток через ssh — для одиночных файлов
ssh -F ssh/ssh_host.conf oldmac 'cat > ~/файл' < локальный_файл

# rsync — для каталогов и всего крупного, умеет докачку
rsync -a --partial -e "ssh -F $PWD/ssh/ssh_host.conf" payload/ oldmac:payload/
```

`rsync` на 10.6 версии 2.6.9 (протокол 29) — современный rsync с ним совместим.

Скорость упирается не в сеть, а в шифрование на старом процессоре: около
3.5 МБ/с при канале в 117 Мбит. 4 ГБ едут примерно 20 минут.

## Ограничение на длительность команды

Если гоняешь SSH из скрипта или агента с таймаутом — длинные операции
(`port install`, компиляция) в одну команду не влезут. Запускать их **на самой
машине, отвязав от сессии**:

```sh
ssh ... 'nohup sudo sh -c "port install ..." > /tmp/install.log 2>&1 < /dev/null &'
```

Без `< /dev/null` и перенаправления вывода процесс останется держать канал SSH,
и команда не вернётся. Без `nohup` — умрёт вместе с сессией.
