# Третий звон

Кооперативная 3D-экшен-RPG на Godot для 1–5 героев и отдельного мастера. Бой в реальном времени,
исходы считаются по d20. Классы: воин, волшебник, плут, жрец; вид из-за плеча и из глаз. Рабочее название репозитория — DNDGAME. Есть первая миссия «Маяк»
(12–20 минут по замыслу) и свободный бой.

- Что уже работает и что дальше: [STATUS.md](STATUS.md)
- Задание на разработку: [ThirdBell-Codex-RU.md](ThirdBell-Codex-RU.md)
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
