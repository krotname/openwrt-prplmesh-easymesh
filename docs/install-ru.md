# Установка `prplmesh-stock` на OpenWrt

[v6.3.2 · OpenWrt 25.12.5 · prplmesh-stock 6.3.2-r1 · prplMesh 6.3.0](release-6.3.2.md)

**[Установка и обновление с 6.3.1-r1 или 6.0.1-r7](release-6.3.2.md#обновление).** Ниже — исторические инструкции для AX6S (v1.0.0) и NanoPi R28S (v1.1.0). Не выполняйте их команды загрузки и установки для v6.3.2.

## Архив: v1.0.0 и v1.1.0

**[English version](install-en.md)** · **[Релиз v1.0.0](https://github.com/krotname/openwrt-prplmesh-easymesh/releases/tag/v1.0.0)** · **[Воспроизводимая сборка](revision-1.md)**

Эта инструкция устанавливает пакет без замены существующих в OpenWrt
`wpad`, `hostapd` и `wpa_supplicant`. После установки пакет выключен. Сначала
настройте и проверьте его, только затем запускайте.

## 1. Проверка совместимости

Готовый бинарник v1.0.0 собран и проверен только на таком контроллере:

| Параметр | Поддерживаемый релизный бинарник |
|---|---|
| Роутер | Xiaomi/Redmi Router AX6S |
| Target OpenWrt | `mediatek/mt7622` |
| Архитектура пакета | `aarch64_cortex-a53` |
| Проверенная прошивка | OpenWrt `25.12.5`, Linux `6.12.94` |
| Обязательные управляющие сокеты AP | `/var/run/hostapd/wl0-ap0` и `/var/run/hostapd/wl1-ap0` |
| Мост LAN по умолчанию | `br-lan` |

OpenWrt 25.12 и новее используют APK. OpenWrt 24.10 и старше используют OPKG,
поэтому опубликованный `.apk` туда установить нельзя. Наличие APK в
development snapshot или совпадение названия архитектуры на другом роутере не
доказывают совместимость. Для другой платформы соберите пакет подходящим SDK и
отдельно проверьте результат. См. официальные материалы OpenWrt об
[APK](https://openwrt.org/docs/guide-user/additional-software/apk) и
[релизе 25.12](https://openwrt.org/releases/25.12/notes-25.12.0).

Первый запуск выполняйте по проводу и только при наличии физического доступа к
роутеру. Сначала выполните команды, которые ничего не изменяют:

```sh
ubus call system board
. /etc/os-release
printf 'release=%s target=%s\n' "$VERSION_ID" "$OPENWRT_BOARD"
apk --print-arch
uci show wireless
ls -l /var/run/hostapd/
uci -q get network.lan.device
```

Остановитесь, если отличаются модель, target, версия или архитектура. Текущий
init-скрипт также проверяет два имени сокетов из таблицы. Если мост LAN, секции
Wi-Fi или сокеты называются иначе, используйте сценарий сборки и проверки
целевого пакета — не подбирайте значения на удалённом роутере методом проб.

## 2. Создание и проверка внешней резервной копии

Следуйте официальной инструкции OpenWrt по
[резервному копированию и восстановлению](https://openwrt.org/docs/guide-user/troubleshooting/backup_restore).
На роутере:

```sh
umask 077
BACKUP="/tmp/backup-${HOSTNAME}-before-prplmesh-$(date +%Y%m%d-%H%M%S).tar.gz"
sysupgrade -b "$BACKUP"
tar -tzf "$BACKUP" >/dev/null
sha256sum "$BACKUP"
printf 'backup=%s\n' "$BACKUP"
```

До продолжения скопируйте показанный путь на другую машину:

```sh
scp root@АДРЕС_РОУТЕРА:/tmp/backup-ROUTER-before-prplmesh-TIMESTAMP.tar.gz .
tar -tzf backup-ROUTER-before-prplmesh-TIMESTAMP.tar.gz >/dev/null
sha256sum backup-ROUTER-before-prplmesh-TIMESTAMP.tar.gz
```

Если современный OpenSSH-клиент не соединяется с SCP-сервером роутера,
повторите копирование с `scp -O`, как указано в документации OpenWrt. Сравните
SHA-256 внешней копии со значением на роутере. Не продолжайте, если архив не
читается или хэши различаются. Единственная копия в `/tmp` не является
резервной.

## 3. Загрузка и проверка пакета

Команды ниже закреплены за документированным v1.0.0, а не за неизвестным
будущим `latest`:

```sh
cd /tmp
wget -O prplmesh-stock-6.0.1-r1.apk \
  https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v1.0.0/prplmesh-stock-6.0.1-r1.apk
wget -O SHA256SUMS \
  https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v1.0.0/SHA256SUMS
sha256sum -c SHA256SUMS
```

Ожидаемый SHA-256 APK для v1.0.0:

```text
6d398614bac7c1c3a5ad42edaf0f9638ce9999e1ea9877e232e81b2bc0f99ddf
```

Не используйте `--allow-untrusted`, пока проверка не выдала `OK`.

## 4. Установка без запуска

Обновите только индексы настроенных репозиториев и установите проверенный
локальный файл. Недостающие зависимости APK получит из настроенных официальных
репозиториев OpenWrt:

```sh
cat /etc/apk/repositories.d/distfeeds.list
apk update
apk add --allow-untrusted ./prplmesh-stock-6.0.1-r1.apk
apk list -I 'prplmesh-stock'
uci -q get prplmesh.config.enabled
```

Последняя команда должна вывести `0`. Если все зависимости уже установлены и
нужна полностью автономная установка, проверенный вариант выглядит так:

```sh
apk --network=no --allow-untrusted add ./prplmesh-stock-6.0.1-r1.apk
```

Не запускайте `apk upgrade`: OpenWrt отдельно предупреждает об опасности
слепого обновления всех пакетов.

## 5. Привязка конфигурации к роутеру

Ещё раз прочитайте реальные секции радио и сокеты hostapd, затем откройте
`/etc/config/prplmesh`:

```sh
uci show wireless
ubus list 'hostapd.*'
ls -l /var/run/hostapd/
vi /etc/config/prplmesh
```

Перед включением проверьте каждый пункт:

- все три значения `REPLACE_WITH_SSID` заменены одним нужным SSID;
- `key_passphrase` и оба поля `key` в профилях BSS заменены нужным паролем;
- `backhaul_wire_iface` указывает на фактический мост LAN (`br-lan` в
  проверенной сборке);
- `mandatory_interfaces` содержит два реальных AP-интерфейса;
- в каждой секции `wifi-device` правильно сопоставлены `hostap_iface`,
  `hostap_iface_steer_vaps`, `wireless_section` и `wireless_device`;
- профиль 2,4/5 ГГц использует выбранную политику защиты, а профиль 6 ГГц —
  SAE;
- во время проверки `enabled` остаётся равным `0`.

Публичный шаблон специально не содержит настоящий SSID и пароль. Не
публикуйте настроенный файл.

Локальная проверка перед запуском:

```sh
if grep -n 'REPLACE_WITH' /etc/config/prplmesh; then
    echo 'STOP: остались незаполненные значения'
    exit 1
fi
test -S /var/run/hostapd/wl0-ap0
test -S /var/run/hostapd/wl1-ap0
uci -q show prplmesh
uci changes prplmesh
uci commit prplmesh
```

Если хотя бы один сокет не найден, оставьте сервис выключенным. Упакованный
init-скрипт также откажется его запускать.

## 6. Контролируемый первый запуск

Запускайте только из проводной сессии:

```sh
uci set prplmesh.config.enabled='1'
uci commit prplmesh
/etc/init.d/prplmesh enable
/etc/init.d/prplmesh start
sleep 5
/etc/init.d/prplmesh status
ps w | grep -E '[i]eee1905_transport|[b]eerocks_(controller|agent)'
logread -e prplmesh | tail -n 100
```

Принимайте установку только при выполнении всех условий:

- проводная сессия управления и обычный шлюз LAN остаются доступны;
- `ieee1905_transport`, `beerocks_controller` и `beerocks_agent` работают без
  цикла перезапусков;
- существующие точки под управлением `wpad`/hostapd продолжают работать;
- каждый ожидаемый EasyMesh-агент виден как отдельный активный узел;
- для каждого проводного агента указан Ethernet, а не режим беспроводного
  повторителя;
- на каждом нужном диапазоне совпадают точные SSID и профиль защиты;
- посторонние проводные клиенты и сервисы в общей LAN остаются доступны.

Эти проверки не доказывают, что работают 802.11r/FT, MLO или роуминг без
потерь. Такие функции проверяются отдельно на всех участвующих точках и
клиентах.

## 7. Остановка, удаление и откат

Чтобы остановить сервис, сохранив пакет и конфигурацию:

```sh
uci set prplmesh.config.enabled='0'
uci commit prplmesh
/etc/init.d/prplmesh stop
/etc/init.d/prplmesh disable
```

Чтобы удалить пакет:

```sh
apk del prplmesh-stock
```

Проверьте, сохранился ли `/etc/config/prplmesh` как изменённый конфигурационный
файл. Удаляйте его вручную, только если он точно больше не нужен. Если после
остановки prplMesh радио не вернулись в прежнее состояние, из проводной сессии
перезагрузите конфигурацию Wi-Fi:

```sh
wifi reload
```

Полное восстановление через `sysupgrade -r` заменяет системную конфигурацию и
требует перезагрузки. Применяйте его только как аварийную процедуру с заранее
проверенным внешним архивом и по официальной инструкции OpenWrt.


## Приложение A. NanoPi R28S только контроллер (v1.1.0)

[Ревизия 4](revision-4.md) исправляет ответы на запросы топологии в режиме отдельного контроллера. В командах ниже для воспроизводимости сохранена версия v1.1.0.

Это приложение описывает FriendlyElec NanoPi R28S в роли проводного
контроллера EasyMesh для существующих узлов Mercusys. Разделы про AX6S выше
не меняются и по-прежнему описывают артефакт v1.0.0 `aarch64_cortex-a53`.
У R28S нет собственного Wi-Fi: он запускает только контроллер, никогда
агента, и никогда не заменяет `wpad`, `hostapd` или `wpa_supplicant`
(на этой платформе их нет).

### A.1. Проверка совместимости

| Позиция | Поддерживаемый бинарь релиза |
|---|---|
| Роутер | FriendlyElec NanoPi R28S (`friendlyelec,nanopi-r28s`) |
| Target OpenWrt | `rockchip/armv8` |
| Архитектура пакета | `aarch64_generic` |
| Линейка прошивки | FriendlyWrt/OpenWrt серии `25.12.5` |
| Требуемый бэкхол | проводной `br-lan` |
| Требуемый режим | `option management_mode 'Multi-AP-Controller'` |

Не ставьте бинарь `aarch64_generic` на AX6S или любой другой роутер,
архитектуру, релиз OpenWrt или development snapshot. Работайте только по
проводному управлению и сохраняйте физический доступ для восстановления.
Сначала эти проверки только на чтение:

```sh
ubus call system board
. /etc/os-release
printf 'release=%s target=%s\n' "$VERSION_ID" "$OPENWRT_BOARD"
apk --print-arch
uci show network | grep -E 'device|ports'
ip link show br-lan
ls /var/run/hostapd/ 2>/dev/null || echo 'no hostapd (expected)'
```

Остановитесь при расхождении board name, target, релиза или архитектуры.
R28S обязан показать `aarch64` в `apk --print-arch` и существующий `br-lan`;
пустой или отсутствующий `/var/run/hostapd/` — ожидаемое состояние
только контроллера, а не ошибка.

### A.2. Резервная копия

Та же внешняя процедура из раздела 2, выполненная на R28S: архив скопировать
на другую машину и сверить SHA-256 до продолжения. Копия только под `/tmp`
восстановлением не считается.

### A.3. Скачивание и проверка

Команды ниже закрепляют описанный артефакт v1.1.0 (не `latest`):

```sh
cd /tmp
wget -O prplmesh-stock-6.0.1-r3-aarch64_generic.apk \
  https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v1.1.0/prplmesh-stock-6.0.1-r3-aarch64_generic.apk
wget -O SHA256SUMS-aarch64_generic \
  https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v1.1.0/SHA256SUMS-aarch64_generic
sha256sum -c SHA256SUMS-aarch64_generic
```

Ожидаемый SHA-256 APK для v1.1.0 (`aarch64_generic`):

```text
b902f819f02cfe9b10f59aef1c229ff5a66a5c2db315f7566da2af8841e76491
```

Не используйте `--allow-untrusted` пока сверка не покажет `OK`.

### A.4. Установка без запуска

```sh
cat /etc/apk/repositories.d/distfeeds.list
apk update
apk add --allow-untrusted ./prplmesh-stock-6.0.1-r3-aarch64_generic.apk
apk list -I 'prplmesh-stock'
uci -q get prplmesh.config.enabled
```

Последняя команда обязана вывести `0`. Полностью офлайн-вариант:

```sh
apk --network=no --allow-untrusted add ./prplmesh-stock-6.0.1-r3-aarch64_generic.apk
```

Не выполняйте `apk upgrade`.

### A.5. Конфигурация только контроллера

Отредактируйте `/etc/config/prplmesh` (только контроллер: проводной
бэкхол, агент только с platform manager, без сокетов hostapd,
без `mandatory_interfaces`):

```sh
uci set prplmesh.config.management_mode='Multi-AP-Controller'
uci set prplmesh.config.backhaul_wire_iface='br-lan'
uci delete prplmesh.config.mandatory_interfaces 2>/dev/null || true
vi /etc/config/prplmesh
```

Замените все плейсхолдеры `REPLACE_WITH_SSID`, `key_passphrase` и `key`
BSS-профилей на нужные значения, затем контрольный прогон:

```sh
if grep -n 'REPLACE_WITH' /etc/config/prplmesh; then
    echo 'STOP: unresolved placeholders remain'
    exit 1
fi
uci -q show prplmesh
uci changes prplmesh
uci commit prplmesh
```

Проверки `test -S /var/run/hostapd/...` здесь намеренно нет: у R28S нет
радио, а init-preflight требует только `ieee1905_transport`,
`beerocks_controller` и бэкхол `br-lan`.

### A.6. Контролируемый первый запуск

Запуск только из проводной сессии:

```sh
uci set prplmesh.config.enabled='1'
uci commit prplmesh
/etc/init.d/prplmesh enable
/etc/init.d/prplmesh start
sleep 5
/etc/init.d/prplmesh status
ps w | grep -E '[i]eee1905_transport|[b]eerocks_(controller|agent)'
ls -l /tmp/beerocks/uds_controller
/opt/prplmesh/bin/beerocks_cli -c bml_nw_map_query
logread -e prplmesh | tail -n 100
```

В режиме контроллера запускаются transport и controller. Локальный агент
остаётся остановленным; сокет platform manager не требуется. Запрос BML
должен подключаться через сокет контроллера и возвращать `BML_RET_OK`.

Принимайте внедрение только при одновременном выполнении:

- проводная управляющая сессия и обычный LAN-шлюз остаются доступны;
- `ieee1905_transport` и `beerocks_controller` работают без рестартов;
  `beerocks_agent` остаётся остановленным;
- мост LAN, DHCP, VLAN/сегментация и доступ только из LAN не меняются;
  ранее доступные LAN/DIRECT-сервисы отвечают;
- каждый ожидаемый агент EasyMesh виден как отдельный активный узел
  с Ethernet-бэкхолом (не беспроводным повторителем);
- точные SSID/профиль безопасности корректны на всех нужных диапазонах
  участвующих точек доступа.

Это проверки внедрения, а не заявления про активные 802.11r/FT, MLO или
бесшовный роуминг. Физические радио- и роуминг-тесты отдельны и считаются
непроведёнными, пока явно не выполнены.

### A.7. Остановка, удаление, откат

```sh
uci set prplmesh.config.enabled='0'
uci commit prplmesh
/etc/init.d/prplmesh stop
/etc/init.d/prplmesh disable
```

Удаление: `apk del prplmesh-stock`. В одном сегменте активен только один
контроллер EasyMesh: пока включён контроллер R28S, контроллер AX6S обязан
оставаться выключенным (и наоборот при миграции). Полное восстановление
системы — проверенным внешним архивом через `sysupgrade -r` как требующая
перезагрузки аварийная операция.
