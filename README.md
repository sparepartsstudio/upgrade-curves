# Upgrade Curves

A Godot 4 editor plugin for roguelite and survivors-like upgrades. It finds every upgrade, weapon or stat Resource of a class in your project, puts them in one table, shows what each stat is at every level, and graphs them side by side so you can see your balance at a glance.

Free and open source under the MIT license. Made by Spare Parts Studio.

Works with Godot 4.3 and newer (tested on 4.3, 4.7.2 and 4.8).

## What it does

* Adds an **Upgrades** screen next to 2D, 3D and Script.
* Lists every saved Resource (`.tres` or `.res`) of the class you pick, including subclasses, in one editable table.
* Edit numbers, text, checkboxes and per-level arrays right in the table. Select several rows to compare them in the graph.
* A level table shows every numeric stat at every level for the selected upgrade.
* A graph compares one stat across all selected upgrades, level by level.
* Full undo and redo. Changes are saved with the Save button or when you save the project.
* Open in Inspector jumps to the selected Resource.

## Install

1. Copy the `addons/upgrade_curves` folder into your project's `addons` folder.
2. Open Project > Project Settings > Plugins and enable **Upgrade Curves**.
3. Click **Upgrades** at the top of the editor.

The `examples` folder is optional. It holds two example classes and nine example upgrades to try the plugin on.

## How your Resources should look

Your upgrade script needs a `class_name` and must extend `Resource`. Exported properties of these types are shown: int, float, bool, String, StringName, and arrays of numbers (typed arrays and packed arrays).

The plugin understands the usual ways level data is written, with no setup:

```gdscript
class_name Weapon
extends Resource

@export var max_level := 8                               # number of levels
@export var damage: Array[float] = [10, 12, 15, 19]      # one value per level, the last one repeats
@export var area := 1.0
@export var area_per_level := 0.1                        # area goes up by 0.1 each level
@export var cooldown := 1.2
@export var cooldown_growth := 0.95                      # cooldown is multiplied by 0.95 each level
@export var pierce := 1                                  # the same at every level
```

* The number of levels comes from an int named `max_level`, `max_levels`, `levels` or `level_count`. Without one, the longest per-level array is used.
* `<stat>_per_level` or `<stat>_step` adds a flat amount each level.
* `<stat>_growth`, `<stat>_mult` or `<stat>_multiplier` multiplies each level.
* In the level table only per-level arrays are editable. Stepped and multiplied values are worked out from their base value and helper, so edit those in the main table.

## Limits

* Only Resources saved as files are found. Resources embedded inside scenes are not listed.
* The `addons` and `android` folders (and hidden folders) are skipped when searching.
* Enums, nested Resources, dictionaries and vectors are not shown in the table. Use the Inspector for those.
* Columns come from the class you pick. If a subclass adds its own properties, open the subclass to see them.

## Upgrade Curves Pro

A paid Pro edition is available on itch.io. It adds bulk edit, curve fill with presets, CSV export and import, and balance graphs from formulas such as damage per second.

## License

MIT. See `addons/upgrade_curves/LICENSE.txt`.
