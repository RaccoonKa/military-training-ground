# 3D Models Credits & Licenses

Список 3D-моделей (`.glb` / `.gltf`), размещённых в `res://assets/models/`.

## Бюджет полигонажа (слабые учебные ПК, Compatibility / OpenGL 3.3)
- Солдаты и инженерные пропы (мины, проволока): ориентир **~500–5 000 треугольников** (не более ~10 000).
- Техника (БТР, БМП): ориентир **~10 000–25 000 треугольников** (не более ~35 000).
- Стараться не добавлять одиночные `.glb` тяжелее **25 МБ**.

## Подключение модели
1. Поместите `.glb` в `res://assets/models/` (имя файла в `snake_case`, например `soldier.glb`, `btr.glb`, `bmp.glb`, `barbed_wire.glb`, `mine.glb`).
2. Откройте соответствующую сцену-обёртку (`scenes/units/*.tscn` или `scenes/props/*.tscn`) и назначьте модель в поле `model_scene`.
3. Масштаб (`model_fit_axis`, `model_target_size`) и выравнивание по земле (`min_y = 0`) уже преднастроены; при необходимости поверните модель по оси `Y` через `model_yaw_offset_deg`, чтобы «нос» смотрел вдоль `-Z`.

## Учёт авторов и лицензий

| Файл | Автор | Источник (URL) | Лицензия | Треугольники | Примечания |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `soldier.glb` | Sketchfab community | Sketchfab | CC | ~3 092 | Подключён в `scenes/units/soldier.tscn` (`Armature|Standing`) |
| `t-72.glb` | Sketchfab community | Sketchfab | CC | ~2 500 (LOD0) | Подключён в `scenes/units/tank.tscn` (отдельная башня `Turret`, `LOD1`/`LOD2` скрыты) |
| `strike_fighters_apcifv_pack.glb` | Sketchfab community | Sketchfab | CC | ~1 425 (`BTR-80A`) / ~1 298 (`BMP-2`) | Подключён в `btr.tscn` (`BTR-80A`, башня `turret_005`) и `bmp.tscn` (`BMP-2`, башня `turret_002`) |
| `bmp_3.glb` | Sketchfab community | Sketchfab | CC | ~206 758 | Резервный высокополигональный файл (не подключён по умолчанию из-за бюджета FPS) |
