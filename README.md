# Третий звон

Кооперативная 3D-экшен-RPG на Godot для 1–5 героев и отдельного мастера. Бой в реальном времени,
исходы считаются по d20 (правила SRD 5.2.1). 12 классов пятого уровня, 9 видов, редактор внешности, заклинания голосом
по-русски, вид из-за плеча и из глаз. Есть первая миссия «Маяк» (12–20 минут по замыслу), свободный бой и тренировочный двор.
Рабочее название репозитория — DNDGAME. На настоящей Windows игра ещё не проверялась.

- Где остановилась работа: [PROGRESS.md](PROGRESS.md)
- Все задания со статусами: [TASKS.md](TASKS.md)
- Идеи на будущее: [IDEAS.md](IDEAS.md)
- Что уже работает и чем проверено: [STATUS.md](STATUS.md)
- Тексты заданий: [ThirdBell-Codex-RU.md](ThirdBell-Codex-RU.md) и [docs/briefs/](docs/briefs/)
- Реализованные правила: [docs/RULES.md](docs/RULES.md)
- Как играть: [docs/WINDOWS.txt](docs/WINDOWS.txt)
- Свой сервер для игры из разных мест: [docs/LINUX-SERVER.txt](docs/LINUX-SERVER.txt)

Проверки и сборка из корня:

    python3 tools/thirdbell/cloud.py check --install   # тесты
    python3 tools/thirdbell/cloud.py both --install    # ZIP клиента и сервера в dist/
    python3 tools/thirdbell/package_check.py           # полная партия на упакованном сервере
    python3 tools/thirdbell/run_local.py               # три окна на одном компьютере

На Windows с установленным Godot: `tools\build.ps1`.

Сборка для Windows: GitHub → Actions → Third Bell → Run workflow → target `windows`.
Ручной запуск появится, когда файл workflow окажется в основной ветке.
