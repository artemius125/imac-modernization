# 03 — Xcode 3.2.6: единственный вход в компиляцию

На голой 10.6 нет ни одного компилятора. MacPorts без него не соберёт даже
собственную базу, поэтому Xcode — первый шаг, до всего остального.

## Какую версию брать

**Xcode 3.2.6 + iOS SDK 4.3** — последняя версия, работающая на 10.6 и до сих пор
доступная бесплатно. Образ `xcode_3.2.6_and_ios_sdk_4.3.dmg`, 4.14 ГБ.

Xcode 4.2 тоже поддерживает 10.6, но требовал платного членства в ADC и в свободном
доступе его нет.

Apple давно не публикует контрольные суммы для этих образов. Максимум, что можно
проверить — совпадение с копией в Internet Archive (размер и MD5) и целостность
самого образа. Формально это доказывает идентичность архивной копии, **а не
подлинность сборки Apple**. Суммы — в `payload/CHECKSUMS.md`.

Целостность DMG без монтирования:

```sh
# в конце образа должен лежать трейлер `koly`
tail -c 512 образ.dmg | od -c | grep -q koly && echo "образ не бит"
```

## Ставить полностью — НЕЛЬЗЯ

Соблазн: смонтировать и запустить `Xcode and iOS SDK.mpkg`. Так делать не стоит,
по двум конкретным причинам.

**1. `MobileDevice.pkg` перетрёт фреймворк iTunes.** Внутри установщика лежит
`MobileDevice.framework` 2011 года. Если на машине iTunes 10.6.3 (2012), полная
установка **откатит фреймворк назад** и может сломать распознавание iOS-устройств.
Критично, если планируется синхронизация с iPhone.

**2. `DeveloperTools.pkg` мусорит в пользовательский `/Applications`.** Его payload
разложен относительно `/Developer` и содержит `./Applications/Utilities`. При
установке в `/` утилиты Xcode высыпаются прямо в пользовательские Программы —
ровно то изменение системы, которого мы избегаем.

Проверить содержимое любого пакета до установки:

```sh
pkgutil --payload-files Packages/DeveloperTools.pkg | head
```

## Ставим поштучно

Достаточно одиннадцати пакетов. Автоматизировано в `scripts/install-xcode.sh`.

```sh
hdiutil attach -nobrowse -noverify образ.dmg
cd "/Volumes/Xcode and iOS SDK/Packages"

for p in DeveloperToolsSystemSupport VersionedDeveloperToolsSystemSupport \
         SystemScript RelocatableScript DeveloperToolsCLI \
         DevSDK gcc4.2 llvm-gcc4.2 clang xcrun; do
  sudo installer -pkg $p.pkg -target /
done
```

Это даёт `gcc-4.2.1`, `clang 1.7`, `make` и заголовки — всё в `/usr/bin`, куда они
и ставились штатно. iOS SDK, симуляторы, документация и Dashcode не нужны.

## Грабли: `installer -target` не принимает каталоги

`MacOSX10.6.pkg` (SDK) и `DeveloperTools.pkg` разложены **относительно `/Developer`**,
но передать этот путь установщику не получится:

```sh
sudo installer -pkg MacOSX10.6.pkg -target /Developer
# → installer: Upgrading at base path /      ← каталог проигнорирован
```

`-target` принимает только тома. В результате SDK оказывается в `/SDKs` вместо
`/Developer/SDKs`. Лечится переносом — файлы те же самые:

```sh
sudo mkdir -p /Developer
sudo mv /SDKs /Developer/SDKs
```

Для `DeveloperTools.pkg` (нужен ради `xcodebuild`) — распаковка payload напрямую.
Это не костыль, а штатный формат пакета:

```sh
pkgutil --expand Packages/DeveloperTools.pkg /tmp/dt
cd /Developer && sudo sh -c 'gzip -dc /tmp/dt/Payload | cpio -idm --quiet'
```

Затем указать системе, где Xcode:

```sh
sudo xcode-select -switch /Developer
xcodebuild -version        # Xcode 3.2.6
```

## Проверка

```sh
gcc --version               # i686-apple-darwin10-gcc-4.2.1
clang --version             # Apple clang version 1.7
echo 'int main(){return 0;}' > /tmp/t.c
gcc -o /tmp/t /tmp/t.c && file /tmp/t
# → Mach-O 64-bit executable x86_64

# сборка против SDK
gcc -isysroot /Developer/SDKs/MacOSX10.6.sdk -arch x86_64 -o /tmp/t2 /tmp/t.c

# и главное — визуал не тронут:
ls /Applications | grep -i xcode      # должно быть пусто
```

`xcodebuild` строго говоря не нужен для наших портов (openssl, curl, python, git —
чистый C с autotools), но MacPorts ругается `No Xcode installation was found`
и часть портов без него не соберётся. Дешевле поставить, чем потом ловить.
