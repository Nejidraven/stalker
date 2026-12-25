---
name: armor-fit
description: Добавить новую броню в stalker-zone из FBX в T-позе. Использовать при «добавь броню».
---
1. В Blender открыт stalker_rig_fingers_weapons.blend (нужны Stalker_Rig, Arms_Mesh, MedNew).
2. Выполнить в Blender, `name` латиницей (heavy, seva...):
   ```python
   exec(open(r"C:\Users\User\Documents\stalker-zone\tools\armor\build.py",encoding="utf-8").read())
   build_armor(r"путь\armor.fbx", "name")
   ```
   Экспорт вражеской модели идёт около 1,5 минуты.
3. Один рендер: кисти, манжеты, противогаз. Если локоть или запястье не там, передать xe, xw и overwrite=True.
4. Предмет: скопировать resources/items/armor_stalker_medium.tres, поменять id, название, защиту, suit_model, arms_model, иконку. Предметы подхватываются из папки сами. Модель врага задаётся в level.tscn (model_path).
5. `tools\check.ps1 -Import`, затем скриншот игрока в броне и вид от первого лица.

Замечания: хват пистолета не менять. Во вражеский glb уходят все actions из blend (147 против 96 у средней брони). blend сохранять можно.
