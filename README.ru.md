# proxy-kill-switch

[![ci](https://github.com/abdulovia/proxy-kill-switch/actions/workflows/ci.yml/badge.svg)](https://github.com/abdulovia/proxy-kill-switch/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/v/release/abdulovia/proxy-kill-switch)](https://github.com/abdulovia/proxy-kill-switch/releases)
[![license](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

[English](README.md) | Русский

Килл-свич для прокси на macOS с отказом в закрытое состояние (fail-closed). Firefox получает отдельный профиль, который запускается только после проверки адреса выхода — нужная страна, закреплённый адрес — и закрывается, как только выход меняется. Чистый bash, без зависимостей.

Браузер с настроенным прокси сам по себе не является fail-closed. Он запускается независимо от того, поднят прокси или нет. WebRTC через STUN может отдать адрес самого компьютера, минуя прокси. А цепочка прокси может перейти на другой выход, и на экране ничего не изменится. Этот инструмент делает неправильный выход невозможным не заметить: ничего защищённого не стартует без подтверждённого выхода, а фоновый guard закрывает профиль, когда выход перестаёт совпадать.

Следует за релизом 0.1.0 английского [README.md](README.md).

## Как это работает

| Команда | Что делает |
|---|---|
| `proxy-kill-switch check` | Проверяет выход: порт прокси, адрес выхода по двум независимым сервисам, страну, закреплённый адрес. Без прокси — ещё и маршрут по умолчанию, IPv6 и резолвер. |
| `proxy-kill-switch browser` | Firefox в отдельном профиле, привязанном к прокси, с WebRTC «только через прокси». Запускается только когда `check` прошёл. |
| `proxy-kill-switch guard install` | Загружает агент launchd: локальные проверки каждые 2 секунды, адрес выхода — каждые 30. Закрывает профиль при утечке. `guard status` показывает, что он видит; `guard run --dry-run` — один раунд, ничего не закрывая. |

```
$ proxy-kill-switch check
pks check: country DE, time zone Europe/Berlin, checking through the proxy

Proxy
  ok    the proxy port accepts connections

Exit address
  ok    Cloudflare: 198.51.100.7 (DE)
  ok    ipify: the same address
  ok    one of the addresses pinned in the config
  —     The proxy resolves the names and chooses the address family: this computer's own resolver and route are no part of it

Time zone
  ok    system: Europe/Berlin

Result: fine (0 errors, 0 warnings, 0 unverified)
```

`check` возвращает 0, если выход в порядке, 1 — при расхождении, 2 — если проверить не удалось. `browser` запускается только при 0.

Guard держит одно из трёх состояний:

| Состояние | Когда | Что делает |
|---|---|---|
| `ok` | Выход в заданной стране и адрес — один из закреплённых. | Ничего. |
| `offline` | Порт прокси закрыт либо выход не отвечает. | Ничего: профилю, привязанному к прокси, некуда отправлять. |
| `leak` | Выход в другой стране или адрес не из закреплённых; либо в `prefs.js` работающего профиля пропали строки прокси или WebRTC. | Закрывает профиль; при изменённых настройках убирает `prefs.js` в сторону. |

Подробности: [docs/how-it-works.md](docs/how-it-works.md) (на английском). Что guard видит и делает — в `~/Library/Logs/proxy-kill-switch/guard.log`; `proxy-kill-switch guard status` показывает это в текущий момент.

## Требования

macOS с её инструментами командной строки (с ними приходят `git` и `make`), штатный bash 3.2, `curl` и [Firefox](https://www.mozilla.org/firefox/). `jq` — только для необязательной проверки маршрутов. Написано под системные инструменты, больше ничего не ставится.

Набор тестов проходит на macOS 15 и 26 на Apple silicon. Intel и более старые системы не проверялись.

## Установка

```
git clone https://github.com/abdulovia/proxy-kill-switch.git
cd proxy-kill-switch
make install
```

`make install` создаёт ссылку в `~/.local/bin`. `make install-short` добавляет короткое имя `pks`. Ничего не копируется: каталог с репозиторием остаётся на месте, `make uninstall` снимает ссылки. Без `make` то же делает `./install.sh`.

## Быстрый старт

1. Конфиг, доступный только вам:

   ```
   mkdir -p ~/.config/proxy-kill-switch
   cp config.example ~/.config/proxy-kill-switch/config
   chmod 600 ~/.config/proxy-kill-switch/config
   ```

2. В нём три строки: страна выхода, её часовой пояс и прокси. Локальный прокси задаётся в `PROXY`; пустой `PROXY` означает, что маршрут системы должен идти через туннель.

   ```
   COUNTRY="DE"
   TIMEZONE="Europe/Berlin"
   PROXY="socks5://127.0.0.1:1080"
   ```

3. Проверить выход, затем закрепить адрес:

   ```
   proxy-kill-switch check
   proxy-kill-switch check --pin
   ```

4. Открыть защищённый профиль:

   ```
   proxy-kill-switch browser
   ```

5. С этого момента закрывать его при утечке:

   ```
   proxy-kill-switch guard install
   ```

Профиль новый и отдельный от Firefox, в котором вы обычно работаете: без истории, cookie, расширений и восстанавливаемой сессии.

Незнакомое сообщение или профиль, который не открывается: [docs/troubleshooting.md](docs/troubleshooting.md) (на английском).

## Ссылки из других приложений

Некоторые приложения открывают ссылку для входа в системном браузере по умолчанию. `proxy-kill-switch browser install-handler` собирает маленький браузер, который передаёт каждую ссылку `http` и `https` в защищённый профиль; сделайте его браузером по умолчанию на время такого входа и верните свой браузер после. `browser remove-handler` его убирает. Подробности: [docs/how-it-works.md](docs/how-it-works.md) (на английском).

## Настройка

Строка конфига — `KEY="value"`; файл читается, а не подключается через `source`. Все ключи: [docs/configuration.md](docs/configuration.md) (на английском).

| Ключ | Что это |
|---|---|
| `COUNTRY`, `TIMEZONE` | Обязательны. Страна выхода, две буквы; её пояс, как в `/usr/share/zoneinfo`. |
| `PROXY` | Прокси, к которому привязан профиль: `http`, `socks5` или `socks5h`, без учётных данных. Пустой — без прокси. |
| `EXIT_IP4` | Закреплённый адрес выхода, его пишет `check --pin`. Пустой: проходит любой адрес в `COUNTRY`. |
| `IF_PATTERN` | Без прокси: интерфейсы, которым должен соответствовать маршрут по умолчанию. По умолчанию `utun` — такие создают VPN-клиенты macOS. |
| `IP_REPUTATION` | `1` — `check` ещё оценивает адрес через proxycheck.io: хостинг, списки прокси и VPN. По умолчанию выключено. |
| `CLASH_API`, `CLASH_API_SECRET`, `ROUTE_HOSTS` | Необязательно: API прокси-клиента, совместимый с Clash, его секрет, если он нужен, и хосты, маршрут которых `check` сверяет через него. |
| `LANGS`, `UI_LANG` | Какие языки предлагаются сайтам и язык интерфейса. |
| `FIREFOX_BIN` | Где Firefox, если инструмент его не нашёл: исполняемый файл с именем `firefox`. |

Переменные на один запуск: `PKS_CONFIG` (другой файл конфига — профили лежат рядом с ним и переезжают вместе с ним), `PKS_DATA_DIR` (другой каталог для профилей), `PKS_LOG` (другой журнал), `PKS_TIMEOUT` (секунды на один запрос), `PKS_FAST` и `PKS_SLOW` (периоды guard).

## Удаление

```
proxy-kill-switch guard uninstall          # агент, и сначала он: launchd запустил бы его снова
proxy-kill-switch browser remove-handler   # если обработчик собирался
make uninstall                             # ссылки; после этого каталог с репозиторием можно убрать
rm -rf ~/.config/proxy-kill-switch         # config и профили вместе с тем, что в них вошло
```

Журнал остаётся в `~/Library/Logs/proxy-kill-switch/`.

## Чего он не делает

- **Это не файрвол.** Между двумя раундами трафик идёт непроверенным: 2 секунды для локальных проверок, 30 для адреса выхода. Жёсткую гарантию даёт правило, разрешающее профилю ходить только к прокси; [docs/security.md](docs/security.md) называет инструменты для этого.
- **Только Firefox и только macOS.** Другие приложения не защищены. Firefox здесь — браузер, чей исполняемый файл называется `firefox` (Firefox, ESR, Developer Edition, Nightly): именно так guard находит процессы профиля. Браузер с другим именем отклоняется, а не остаётся без защиты.
- **Он не меняет то, что сайт может узнать о браузере кроме адреса**, и не меняет то, где вы находитесь. Какая служба какую страну или адрес разрешает — политика этой службы.
- **Оператор прокси видит, куда идёт трафик.**

Что профиль меняет в браузере: [docs/webrtc.md](docs/webrtc.md). Модель угроз: [docs/security.md](docs/security.md).

## Сеть

`check` и `guard` обращаются к Cloudflare и ipify за адресом выхода; без прокси — ещё к ipinfo.io и к имени, которое хостит Google, для проверки DNS; при `IP_REPUTATION="1"` — к proxycheck.io. С прокси каждый из этих запросов идёт через него. Полный список: [docs/network.md](docs/network.md) (на английском).

## Похожие проекты

- [vpn-kill-switch/killswitch](https://github.com/vpn-kill-switch/killswitch) — килл-свич для VPN-клиентов на macOS. Этот инструмент — про прокси и один профиль браузера.
- [InterceptSuite/ProxyBridge](https://github.com/InterceptSuite/ProxyBridge) направляет TCP и UDP приложения в SOCKS5-прокси на уровне системы; [objective-see/LuLu](https://github.com/objective-see/LuLu) — файрвол. Любой из них закрывает то, что не может закрыть guard, работающий опросом.
- [pyllyukko/user.js](https://github.com/pyllyukko/user.js) — усиленная конфигурация Firefox. Этот инструмент пишет те несколько строк, которые важны для выхода.

## Вопросы и сообщения об ошибках

Что-то в документации непонятно или инструмент делает не то, что написано: [откройте issue](https://github.com/abdulovia/proxy-kill-switch/issues). Уязвимость — не для issue: [SECURITY.md](SECURITY.md).

## Разработка

```
make check     # shellcheck на самом строгом уровне, shfmt, публичный аудит, тесты
```

Тестам нужен `bats-core` (`brew install bats-core`). Некоторым нужны `jq` или `python3` — без них они пропускаются. Сеть подменяется дублями. Остальное — в [CONTRIBUTING.md](CONTRIBUTING.md) (на английском).

## Лицензия

[MIT](LICENSE)
