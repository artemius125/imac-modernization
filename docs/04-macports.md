# 04 — MacPorts и современный тулчейн

Здесь машина и получает современную криптографию. Всё ставится в `/opt/local`,
`/usr/bin` и `/System` не трогаются вообще.

## Курица и яйцо, которого не было

Главное опасение перед началом: MacPorts качает исходники по HTTPS, а машина
не умеет TLS 1.2 — значит не скачает ничего и не соберёт даже сам себя.

**Проверено на живой машине — опасение не подтвердилось:**

```sh
nc -z -w5 rsync.macports.org 873          # достижим
curl -sI http://distfiles.macports.org/   # 200, без редиректа на HTTPS
```

- `port selfupdate` синхронизирует дерево портов **по plain rsync**, TLS не нужен;
- дистфайлы отдаются **по обычному HTTP** — MacPorts зеркалирует всё к себе,
  и до апстримов с их современным TLS дело не доходит.

Вывод: MacPorts на 10.6 самодостаточен. Ставить прокси ради бутстрапа не нужно.

## Ключевая находка: готовые бинарники живы

Для `darwin_10 x86_64` MacPorts **до сих пор собирает бинарные архивы**:

```
--->  Fetching archive for openssl
--->  Installing openssl @3_31
```

Весь граф зависимостей — openssl3, curl и два десятка библиотек — приезжает
архивами по HTTP, **без единой компиляции**. Это меняет оценку работ с часов
на минуты. Компилировать приходится только то, для чего архива не нашлось
(в нашем случае — git) либо что собирается с изменённым Portfile.

Отдельный приз: порт **`libcxx`**. В 10.6 нет libc++ как класса — только
libstdc++ от GCC 4.2, и это считалось стеной для всего современного C++.
MacPorts привозит `libcxx 5.0.1`, и стена исчезает.

## Установка

```sh
sudo installer -pkg MacPorts-2.12.5-10.6-SnowLeopard.pkg -target /
export PATH=/opt/local/bin:/opt/local/sbin:$PATH
sudo port -v selfupdate                # ~41 000 портов, по rsync
sudo port install legacy-support       # шимы современных системных вызовов для 10.6
```

`legacy-support` подкладывает 10.6 то, чего в ней нет (`clock_gettime`,
`getentropy`, `utimensat`) — от него зависят сотни портов.

## Тулчейн

```sh
sudo port install openssl3 curl curl-ca-bundle
sudo port install openssh python312 git
sudo port install py312-pip
sudo port select --set pip pip312
```

Долгие установки запускать отвязанно от SSH-сессии — см.
[02-подключение-с-linux.md](02-подключение-с-linux.md).

Что получается:

| Порт | Версия | Было в системе |
|---|---|---|
| openssl3 | 3.6.3 | 0.9.8y |
| curl | 8.21.0 (+http2 +brotli +zstd +idn +psl) | 7.19.7 |
| openssh | 10.4p1 | 5.2p1 |
| python312 | 3.12.13 | 2.6.1 |
| py312-pip | 26.0.1 | — |
| git | 2.55.0 | — |
| libcxx | 5.0.1 | отсутствует в 10.6 |

## PATH

Установщик MacPorts может **не создать** `~/.profile`. Тогда в терминале ничего
не найдётся, хотя всё установлено. Создать вручную:

```sh
cat >> ~/.profile <<'EOF'
export PATH=/opt/local/bin:/opt/local/sbin:$PATH
export MANPATH=/opt/local/share/man:$MANPATH
# скрипты пакетов, поставленных через `pip install --user`
export PATH="$HOME/Library/Python/3.12/bin:$PATH"
EOF
```

> **Грабли.** `~/.profile` читается **при запуске оболочки**. Уже открытое окно
> Терминала о нём не узнает — нужно новое окно либо `source ~/.profile`.
> Классический симптом: «поставили, а команда не найдена».

## pip — отдельный пакет

`python312` **не тянет pip за собой**. Пока не поставлен `py312-pip`, будет:

```sh
python3.12 -m pip --version      # No module named pip
```

После `port install py312-pip` и `port select --set pip pip312` появляется
короткое имя `pip` в `/opt/local/bin/pip`.

Пакеты ставятся с pypi по-настоящему — TLS до `pypi.org` работает:

```sh
pip install --user requests
python3.12 -c 'import requests; print(requests.get("https://pypi.org").status_code)'
# → 200
```

## Проверка результата

```sh
openssl version                  # OpenSSL 3.6.3
curl --version | head -1         # curl 8.21.0 ... OpenSSL/3.6.3

for u in https://www.google.com https://github.com https://letsencrypt.org; do
  curl -s -o /dev/null -w "%{http_code} verify=%{ssl_verify_result} $u\n" "$u"
done
# → 200 verify=0  (ноль = цепочка проверена, а не просто «соединилось»)

echo | openssl s_client -connect github.com:443 -brief 2>&1 | grep -i protocol
# → Protocol version: TLSv1.3
```

TLS 1.3 на Snow Leopard — это и есть цель проекта.
