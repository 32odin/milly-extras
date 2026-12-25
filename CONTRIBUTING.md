# Contributing to Milly Extras

Спасибо за интерес к Milly! Репозиторий курируемый: PR проходит проверку CI и
ревью мейнтейнера, после мержа CI подписывает и публикует пакет.

## DCO

Каждый коммит должен быть подписан:

```bash
git commit --signoff -m "feat: add my plugin"
```

Строка `Signed-off-by: Name <email>` означает согласие с Developer Certificate
of Origin и лицензией репозитория AGPL-3.0-only (см. `LICENSE`).

## Плагины (`plugins/<id>/`)

1. Создайте папку с `id` в имени: строчные/заглавные латинские буквы, цифры,
   `.`, `_`, `-`; без ведущей точки. Префикс `milly.` и id встроенных плагинов
   зарезервированы.
2. Обязательные файлы: `manifest.toml`, `main.lua`, `README.md`, `LICENSE`.
   Дополнительно можно `assets/**` (только безопасные относительные пути).
3. `manifest.toml`:
   - `id` совпадает с папкой, `version` — semver (`x.y.z`);
   - `api_version` не выше `MAX_API_VERSION` в `scripts/common.py` (актуальное
     значение берётся из этого файла, а не из примеров);
   - `entry = "main.lua"`;
   - `permissions` перечисляет только реально нужные права, а `README.md`
     объясняет каждое из них;
   - при изменении плагина **поднимайте версию** — опубликованный ассет с той же
     версией изменить нельзя.
4. Lua-пак работает в песочнице Milly: без `os`/`io`/`require`, без сети и
   доступа к файловой системе; UI описывается декларативно (`milly.view`,
   `Scene`). См. `docs/LUA-PLUGINS.md` и `docs/PLUGIN-UI.md` в репозитории Milly.
5. Лицензия плагина — AGPL-3.0-only или совместимая (MIT/Apache-2.0/BSD/CC0).
   Токены, ключи и приватные данные в PR не принимаются.

## Темы (`themes/<name>/`)

1. Обязательные файлы: `theme.toml`, `README.md`, `LICENSE`, `preview.png`.
   Превью генерируется: `python3 scripts/preview.py themes/<name>`.
2. `theme.toml` содержит `mode = "light" | "dark"` и все 20 цветов
   `[colors]` в формате `#rrggbb`. Имя папки не может быть встроенным:
   `light`, `dark`, `night`, `paper`, `dusk`, `system`.
3. Контраст проверяется как в Milly: primary/editor на фоне ≥ 4.5,
   secondary/link ≥ 3.0.
4. Принимаются только темы с лицензией MIT/CC0 (или письменным разрешением
   автора). Сохраните исходный `LICENSE` и укажите в `README.md` название,
   автора, ссылку на оригинал и что это адаптация палитры под токены Milly.
   Темы под GPL (например ITS Theme, AnuPpuccin) не принимаются.
5. Не копируйте CSS Obsidian: Milly поддерживает только 20 цветовых токенов.

## Пресеты (`presets/<name>/`)

`vault.toml` и `README.md` с описанием. Никаких секретов, токенов и личных
настроек.

## Локальная проверка

```bash
python3 scripts/validate.py
python3 -m unittest discover -s scripts -p "test_*.py" -v
python3 scripts/pack.py --out dist
python3 scripts/catalog.py build --dist dist --out dist/catalog.json
```

Публикация (после мержа) выполняется workflow `publish.yml`: сборка →
подпись → GitHub Releases → `catalog.json` → GitHub Pages. Ключ подписи
добавляется только мейнтейнером в secret `MILLY_CATALOG_SIGNING_KEY` (base64
от файла приватного ключа minisign).
