# Fedora Silverblue для Lenovo Legion

Персональный [образ BlueBuild](recipes/recipe.yml) для x86-64 на базе [Silverblue 45 с NVIDIA Open](https://github.com/blue-build/base-images/blob/main/recipes/fedora-silverblue-nvidia-open-latest.yml). GNOME работает со штатными настройками. Рецепт не устанавливает дополнительные расширения Shell, темы или панели.

## Что входит в систему

| Где установлено | Компоненты |
| --- | --- |
| Образ ОС | GNOME Shell, настройки, онлайн-аккаунты, «Диски», системный монитор, Nautilus, GNOME Software, терминал Ptyxis и Bash |
| Образ ОС | Драйвер NVIDIA и кодеки из базы, Git, `android-tools` (`adb` и `fastboot`), виртуализация, Docker, Podman, AmneziaVPN, Sota Connect |
| Flathub после загрузки | Текстовый редактор, Loupe, Papers, Showtime, File Roller, калькулятор, календарь, часы, контакты, погода, карты, камера, символы и шрифты |
| Flathub после загрузки | Chrome, Firefox, VS Code, Discord и [Extension Manager](https://flathub.org/apps/com.mattjakeman.ExtensionManager) |

[Список Flatpak](recipes/flatpaks.yml) можно менять независимо от системных пакетов. Приложения устанавливаются для всех пользователей. Steam и ProtonUp-Qt в список не включены. При необходимости Steam можно установить из Flathub через GNOME Software. Дополнительных правил udev для Steam рецепт не добавляет.

## Сборка и проверка

[GitHub Actions](.github/workflows/build.yml) использует прежнее имя пакета `ghcr.io/rosenturn/template`. База закреплена на Fedora 45.

Для [локальной проверки и сборки](https://blue-build.org/how-to/local/) на машине с BlueBuild CLI и Podman выполни из корня проекта следующие команды.

```bash
bluebuild generate -d recipes/recipe.yml
bluebuild build recipes/recipe.yml
```

Для проверки подписи опубликованного образа используй доверенную копию открытого ключа из репозитория.

```bash
cosign verify --key cosign.pub ghcr.io/rosenturn/template:45
```

## Переход с Arch и установочный ISO

С Arch нужна новая установка. Сначала дождись успешной сборки нужного коммита в GitHub Actions и проверь подпись выше. Локальные правки сами по себе не попадут в GHCR. Для [установочного ISO BlueBuild](https://blue-build.org/how-to/generate-iso/) с обновлениями из опубликованного образа выполни из корня проекта

```bash
mkdir -p ../silverblue-installer
sudo "$(command -v bluebuild)" generate-iso --variant silverblue \
  --output-dir "$PWD/../silverblue-installer" --iso-name legion-silverblue-45.iso \
  image ghcr.io/rosenturn/template:45
cd ../silverblue-installer
sha256sum -c legion-silverblue-45.iso-CHECKSUM
```

Если используешь локальную сборку для теста, проверь источник обновлений после установки через `bootc status`. Для постоянной установки ожидается `ghcr.io/rosenturn/template:45`. Пока в реестре осталась старая версия, обновление может вернуть прежний состав системы.

1. Проверь ISO в виртуальной машине с UEFI, 8 ГиБ памяти и отдельным виртуальным диском от 64 ГиБ. Это установщик Anaconda. Чтобы протестировать GNOME, установи систему в виртуальной машине и загрузи её с виртуального диска.
2. Перед переносом проверь резервную копию на отдельном носителе. Сохрани в том числе диски виртуальных машин, данные контейнеров и нужные настройки из `/etc`. Откат системы не восстанавливает пользовательские данные.
3. Запиши ISO на флешку через Fedora Media Writer. Для чистой установки на оба SSD открой в Anaconda **Change destination**, сверь модели и ёмкости дисков и выбери оба SSD. Режим **Use entire disk** удалит все разделы на выбранных дисках, включая старый `/home`. Перед подтверждением проверь итоговую разметку на экране **Review and install**.

## Первое включение

1. Подключись к сети. В образе нет браузера до установки Flatpak. Статус установки можно проверить в Ptyxis командами ниже.
2. В параметрах GNOME выбери основной браузер. Если понадобится трей, найди в Extension Manager расширение **AppIndicator and KStatusNotifierItem Support** и установи его для своей учётной записи.
3. Для Sota Connect один раз [настрой доступ к службе](#sota-connect). Ключи Sota и Amnezia Premium вводи только в приложениях.
4. Запусти virt-manager, выбери локальное подключение QEMU/KVM и проверь запуск гостя с UEFI и выходом в сеть через NAT.
5. На ноутбуке проверь `nvidia-smi`, частоту внешнего монитора, звук и пробуждение с закрытой крышкой.

```bash
systemctl status system-flatpak-setup.timer
journalctl -b -u system-flatpak-setup.service
flatpak list --system --app
```

[Модуль default-flatpaks](https://blue-build.org/reference/modules/default-flatpaks/) сверяет список при каждой загрузке. Чтобы приложение после удаления не установилось снова, исключи его из рецепта и обнови образ. При переходе с существующей системы обрати внимание, что модуль по умолчанию заменяет системный репозиторий Fedora Flatpak на Flathub и может удалить установленные из него приложения.

### Контейнеры и виртуализация

Docker использует пакеты Fedora Moby Engine, Docker CLI, Compose и Buildx. Служба запускается по запросу через docker.socket. Пользователь автоматически не добавляется в группу docker. Podman работает от обычного пользователя. У этих движков отдельные хранилища.

```bash
podman info
sudo docker version
sudo docker compose version
sudo docker buildx version
virt-host-validate qemu
virsh -c qemu:///system list --all
virsh -c qemu:///system net-list --all
```

Для разовых консольных утилит предусмотрен [Homebrew](https://blue-build.org/reference/modules/brew/). Модуль рассчитан на пользователя с UID 1000. После первого запуска в Ptyxis можно выполнить `brew install ripgrep` и `brew uninstall ripgrep` без перезагрузки. Встроенный терминал VS Code Flatpak находится в песочнице. Команда `host-spawn bash` открывает системную оболочку.

## Amnezia Premium

[Скрипт](files/scripts/install-amnezia.sh) проверяет SHA-256 и извлекает клиент, службу, плагины и библиотеки из [официального релиза 5.1.1.10](https://github.com/amnezia-vpn/amnezia-client/releases/tag/5.1.1.10). [Исходники этой версии](https://github.com/amnezia-vpn/amnezia-client/tree/5.1.1.10) и файлы лицензий в `files/system/usr/share/licenses/AmneziaVPN` соответствуют упакованному клиенту.

Компоненты находятся в `/usr/lib/AmneziaVPN`. Служба включена при сборке, а клиент запускается через XWayland. Обновляй версию и SHA-256 в скрипте вместе, сверяя содержимое нового релиза. Встроенный установщик в работающей системе не нужен.

Проверка службы после загрузки и при ошибках подключения

```bash
systemctl status AmneziaVPN.service
journalctl -b -u AmneziaVPN.service
```

Проверить упаковку без изменения установленной системы можно на x86-64 с Bash, Python 3, 7z, glibc и библиотеками из [amnezia.yml](recipes/amnezia.yml).

```bash
stage=$(mktemp -d)
DESTDIR="$stage" bash files/scripts/install-amnezia.sh
desktop-file-validate "$stage/usr/share/applications/AmneziaVPN.desktop"
systemd-analyze --root="$stage" verify --man=no --recursive-errors=no AmneziaVPN.service
```

## Sota Connect

Модуль [Sota Connect](recipes/sota.yml) включён вместе с AmneziaVPN. [Скрипт](files/scripts/install-sota.sh) проверяет SHA-256 [официального RPM 1.9.8](https://github.com/sotavpn/sotavpn-app/releases/tag/v1.9.8). Обе службы запускаются при загрузке. Для обычной смены VPN отключи текущее соединение перед подключением второго.

При сборке образа локальной учётной записи ещё нет. Группа `sota-connect` даёт доступ к управлению туннелем и чтению его настроек. После первого запуска установленной системы выполни из своей учётной записи в Ptyxis

```bash
sudo usermod -aG sota-connect "$USER"
```

Выйди из сеанса GNOME и войди снова. Проверь, что `id -nG` выводит `sota-connect`, а `systemctl is-active sota-connect.service` возвращает `active`. Затем открой Sota Connect из списка приложений GNOME.
