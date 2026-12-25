# Milly Extras

Плагины, темы и пресеты vault для [Milly](https://github.com/32odin/Milly) от
сообщества. Официальный подписанный каталог плагинов:

```text
https://32odin.github.io/milly-extras/catalog.json
```

## Установка

### Плагины

Откройте **Настройки → Плагины → Catalog URL**, вставьте ссылку на каталог и
нажмите **Refresh catalog**. Milly проверяет SHA-256 и minisign-подпись каждого
пакета встроенным ключом каталога.

### Темы

В Milly откройте **Настройки → Плагины → Открыть каталог расширений → Темы**,
чтобы установить и применить тему с превью в один клик. Для ручной установки
скопируйте папку темы в vault и укажите её в профиле:

```text
<vault>/.milly/themes/<name>/theme.toml
```

```toml
# <vault>/.milly/vault.toml
[appearance]
theme = "<name>"
```

Превью и README тем лежат в [`themes/`](themes/) и на странице
<https://32odin.github.io/milly-extras/>.

### Пресеты

Готовые примеры `.milly/vault.toml` — в [`presets/`](presets/). В Milly откройте
**Настройки → Плагины → Открыть каталог расширений → Пресеты → Применить
профиль**, чтобы заменить профиль vault в один клик, или скопируйте `vault.toml`
вручную. Это только шаблоны; ваши настройки приложения и токены никуда не
отправляются.

## Структура

```text
plugins/<id>/       исходники Lua-пака: manifest.toml, main.lua, assets/, README, LICENSE
themes/<name>/      тема Milly: theme.toml, preview.png, README, LICENSE
presets/<name>/     шаблон профиля vault: vault.toml, README
scripts/            валидация, сборка, каталог, релиз, превью и Lua-тесты (Python 3, только stdlib)
site/               статический индекс Pages; catalog.json генерирует CI
catalog.json        генерируется при публикации, руками не правится
```

## Модель публикации

- Каждая версия плагина детерминированно собирается в CI, подписывается
  ключом каталога Milly и прикрепляется к GitHub Release
  (`plugin-<id>-v<version>`).
- Приватный ключ подписи хранится только в GitHub Actions secret
  `MILLY_CATALOG_SIGNING_KEY` и никогда не попадает в репозиторий.
- Контрибьюторы присылают PR; мейнтейнер делает ревью; после мержа CI
  публикует. Ключ подписи контрибьюторам не нужен.
- Автор плагина также может распространять пак через собственный репозиторий
  и GitHub Releases — Milly поддерживает это как отдельный источник.

## Участие

См. [CONTRIBUTING.md](CONTRIBUTING.md). Кратко: одна папка на плагин или тему,
настоящие `LICENSE` и `README.md`, DCO sign-off, `python3 scripts/validate.py`
должен проходить.

## Лицензия

Код и документация репозитория: AGPL-3.0-only (см. `LICENSE`). Плагины сохраняют
лицензию из своей папки (AGPL-3.0-only или совместимая). Темы сохраняют
исходную лицензию MIT и атрибуцию в папке темы.
