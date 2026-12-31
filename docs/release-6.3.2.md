# v6.3.2 · prplmesh-stock 6.3.2-r1 · OpenWrt 25.12.5

[English](#upgrade) · [Русский](#обновление) · [6.0.1-r7 / v1.2.1](revision-7.md)

| Hardware | OpenWrt target | APK suffix (`arch`) | Typical mode |
| --- | --- | --- | --- |
| NanoPi R28S | `rockchip/armv8` | `aarch64_generic` | `Multi-AP-Controller` |
| Xiaomi/Redmi AX6S | `mediatek/mt7622` | `aarch64_cortex-a53` | `Multi-AP-Controller-and-Agent` |

## Upgrade

This project’s v6.3.2 uses the official prplMesh 6.3.0 sources. The [OpenWrt recipe](../package/prplmesh-stock/Makefile) sets the package version to `6.3.2-r1`. This is a naming release: the tested code and fixes from v6.3.1-r1 are unchanged, while the package version is aligned with the project version. Libraries under `/usr/lib` keep `.so.6.3.0`; do not rename them or copy libraries from 6.0.1-r7.

**What changed.** When the kernel reuses a PID from a stale PID file, startup cleanup checks the caller’s PID before sending signals. It no longer terminates itself or waits 15 seconds for itself to exit. Cleanup of a different matching process is unchanged.

**Carried forward from r7.** Standalone controllers answer wired topology queries without a local agent. If the bridge socket is lost, traffic triggers retries with a delay capped at 60 seconds. Link-up can trigger immediate recovery; retired ports stay excluded. The controller skips unspecified SSID policies, avoids writes to a disabled data model and keeps routine BML visits at debug level. Empty association frames do not erase known client capabilities. OpenWrt retains its own Wi-Fi daemons.

1. Use wired access and independent recovery. Before interrupting an active router, arm a timed recovery mechanism. Run [A](#a) and compare the board, target and release with the table. A CPU family alone is not enough. For an upgrade, confirm `prplmesh-stock-6.3.1-r1` or the older `prplmesh-stock-6.0.1-r7` and note the current role and enabled state.
2. Run [B](#b) in a fresh directory. Compare the APK digest with the trusted release digest; `--allow-untrusted` skips package signature enforcement. Stop on errors, missing dependencies, removals or unrelated changes.
3. Stop the active service only after the simulation succeeds. Run [C](#c) in the same shell. Upgrade in place without uninstalling. Preserve `/etc/config/prplmesh` and `/etc/prplmesh/`; review any `.apk-new` files locally before starting. Do not overwrite working settings with defaults.
4. On a fresh install leave the service disabled until you map the [AX6S](install-en.md#5-map-the-local-configuration) or [NanoPi](install-en.md#a5-controller-only-mapping) settings. Use only the configuration sections, not the old APK commands. On upgrade, restore service only if it was running. See [D](#d).

## Обновление

Версия проекта — v6.3.2, пакет OpenWrt — `prplmesh-stock 6.3.2-r1`, официальные исходники prplMesh — 6.3.0. Это выпуск для согласования названия: проверенный код и исправления v6.3.1-r1 сохранены без изменений, а версия пакета приведена к версии проекта. Библиотеки в `/usr/lib` сохраняют суффикс `.so.6.3.0`. Не переименовывайте их и не переносите библиотеки из 6.0.1-r7.

**Исправление запуска.** Если ядро повторно выдало процессу PID из старого файла, процесс больше не посылает сигналы самому себе и не ждёт 15 секунд собственного завершения. Остановка другого процесса с подходящим именем не меняется.

**Сохранено из r7.** Контроллер без локального агента отвечает на проводные запросы топологии. При потере сокета моста передача данных вызывает повторные попытки с задержкой до 60 секунд. Подъём канала позволяет восстановиться сразу, выведенные порты не опрашиваются. Контроллер пропускает незаданные политики SSID и записи в отключённую модель данных. Штатный обход станций BML остаётся на уровне отладки. Пустой кадр ассоциации не стирает известные возможности клиента. Пакет не заменяет службы Wi-Fi OpenWrt.

1. Подключитесь по кабелю и обеспечьте независимый доступ для восстановления. Перед остановкой на действующем роутере включите автономный откат по таймеру. Выполните [A](#a), сверьте модель, платформу и версию OpenWrt с таблицей. Одного совпадения процессора недостаточно. При обновлении проверьте, что установлен `prplmesh-stock-6.3.1-r1` или более старый `prplmesh-stock-6.0.1-r7`, запомните роль и состояние службы.
2. Выполните [B](#b) в пустом каталоге. Сверьте SHA-256 пакета с доверенной суммой релиза: `--allow-untrusted` отключает обязательную проверку подписи. При ошибках, нехватке зависимостей, удалении пакетов или посторонних изменениях остановитесь.
3. Только после успешной симуляции остановите работающую службу. Выполните [C](#c) в той же оболочке без удаления старого пакета. Сохраните настройки `/etc/config/prplmesh` и `/etc/prplmesh/`, до запуска локально сравните появившиеся файлы `.apk-new` с действующими. Не заменяйте рабочие настройки шаблонами.
4. При первой установке оставьте службу выключенной до настройки [AX6S](install-ru.md#5-привязка-конфигурации-к-роутеру) или [NanoPi](install-ru.md#a5-конфигурация-только-контроллера). Используйте только раздел 5 или A.5, а не архивные команды установки. При обновлении запускайте службу, только если она работала. См. [D](#d).

### A

```sh
ubus call system board
apk --print-arch
apk list --installed prplmesh-stock
uci -q get prplmesh.config.enabled
uci -q get prplmesh.config.management_mode
ubus call service list '{"name":"prplmesh"}'
```

### B

```sh
case "$(. /etc/os-release; printf %s "$OPENWRT_BOARD")" in
  rockchip/armv8) arch=aarch64_generic ;;
  mediatek/mt7622) arch=aarch64_cortex-a53 ;;
  *) echo "Unsupported target" >&2; exit 1 ;;
esac
url=https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v6.3.2
pkg=prplmesh-stock-6.3.2-r1-$arch.apk
wget "$url/$pkg" && wget "$url/SHA256SUMS-$arch" &&
sha256sum -c "SHA256SUMS-$arch" && sha256sum "$pkg" &&
apk --no-network --allow-untrusted --simulate add "./$pkg"
```

### C

```sh
# Active service only / Только для работающей службы:
# /etc/init.d/prplmesh stop
sha256sum -c "SHA256SUMS-$arch" &&
apk --no-network --allow-untrusted add "./$pkg" &&
apk list --installed prplmesh-stock
```

### D

On first start only, after validating settings, run `uci set prplmesh.config.enabled=1` and `uci commit prplmesh`. Check for stable PIDs, the expected roles and reachable wired peers. Confirm LAN and management access before cancelling timed recovery.

Только для первого запуска после проверки профиля выполните `uci set prplmesh.config.enabled=1` и `uci commit prplmesh`. Проверьте стабильность PID, состав процессов и доступность проводных узлов. Отменяйте таймер восстановления только после проверки локальной сети и доступа к управлению.

```sh
/etc/init.d/prplmesh start
/etc/init.d/prplmesh status
ubus call service list '{"name":"prplmesh"}'
logread -e prplmesh
# Controller only / На узле с ролью контроллера:
/opt/prplmesh/bin/beerocks_cli -c bml_nw_map_query
```

| Mode | Expected procd instances / Процессы |
| --- | --- |
| `Multi-AP-Controller` | `transport`, `controller` |
| `Multi-AP-Agent` | `transport`, `agent` |
| `Multi-AP-Controller-and-Agent` | `transport`, `controller`, `agent` |
