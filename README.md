# MBEEE: Model Builder Edited Edited Edited

A roblox studio plugin that compiles models for [Waste of Space](https://www.roblox.com/games/4490046941)

A maintained fork of [MBEE](https://create.roblox.com/store/asset/11707735968), which is no longer updated.

## Features

- Automatic ~~dpaste.org~~ ([currently down](https://github.com/DarrenOfficial/dpaste/issues/274#issuecomment-3553595409)) & GitHub Gist uploading
- Faster compile times
- 3D Part surface type editor
- Automatic wireless ID securing. Prefix any `Antenna`/`Router`/etc ID with % to automatically randomize its ID at compile time.
- Builtin mirror tool (fork of stravant's, edited to work with wos parts)
- Range and capacity visualizations for parts like `EnergyShield` & `PowerCell`
- Edit `Microcontroller` code in a script with type checking from [Arvid's documentation](https://github.com/ArvidSilverlock/Pilot.lua-Luau-LSP)
- Part name & config autocomplete
- Support for decompiling pre-2024-wipe model codes
- Get resource cost of a model in LUA, JSON, or human-readable text
- Extra developer parts like `DevSource`, `DevSink`, and more that aren't shown in the official tools
- Customizable UI colors
- Support for adding and configuring part components like `Blade` and `Door`
- Dropdowns for multiple-choice configurations like `Polysilicon`, `Apparel`, `Extractor`, and more
- Currently more up-to-date than the official tools
- Warning symbols for parts that can't be loaded in testing zone (blue), can't be crafted in the universe (orange), or both (red). They can be hidden in the settings
- Change part types in bulk, ie, replacing `Iron` with `Titanium`
- Spawn wedges and other templates with a template material
- Ignores non-wos parts by default, it won't accidentally compile random parts like Handles in rigs
- Overlap & Malleability checking
- Duplicate checking: finds parts left in the place of the one they were duplicated from, and selects them for you
- Compile history: every build you compile is kept in the place, with a 3D view. Copy, decompile, rename or delete it from there ("History" in the main window)
- Import Model: rebuilds a 3D model (`.stl` or `.obj`, from Blender or a 3D print site) out of wedges or blocks. You choose the size (type it, or drag the slider), the material and how many parts it may take. No part gets larger than the material allows, so make a model larger here and not with Studio's scale tool. Blocks that would be too large become hollow
- Create and add custom ("randmat") materials from the universe
- New parts have the same size and settings as in the game. Change any of them under "Part Defaults" in the settings
- Select only one kind of part, or everything but that, from the Part Configurer
- Bins take the color of the resource they are set to
- Active anchors are red in Studio, but compile with their own color

## History

The original [MBTools](https://create.roblox.com/store/asset/6724254977) was developed by Austism and later by [Hexcede](https://www.roblox.com/users/35904028/profile).
[MBE](https://www.roblox.com/library/10075508989/WoS-MBTools-EDITED) is a fork of Austism's MBTools, created by [Crenbow](https://www.roblox.com/users/306951138/profile/). It added quite a few quality of life features but was unfortunately retried when Crenbow left. [MBEE](https://create.roblox.com/store/asset/11707735968) is a further fork, developed by [creare](https://www.roblox.com/users/857491600/profile). MBEEE carries on from there.

## Contributing

[`tools/`](https://github.com/thecreare/wos-mbee/tree/main/tools) contains partially documented tools used to keep mbee up to date.

### Setting up a local environment

1. [Fork](https://github.com/thecreare/wos-mbee/fork) this repository
2. [git clone](https://docs.github.com/en/repositories/creating-and-managing-repositories/cloning-a-repository) your new repository
3. Navigate into the `wos-mbee/` directory
4. Run `rokit install` to install the development tools
5. Run `wally install` to install the dependencies
6. Run `rojo serve` to start the Rojo server
7. If you don't have the Rojo plugin installed in Roblox Studio, run `rojo plugin` to install it
8. Create a new place in Roblox Studio & click the "Connect" button in the Rojo menu

### Rebuilding the plugin as you edit

1. Install [Rokit](https://github.com/rojo-rbx/rokit/releases/latest) (once)
2. In Studio's settings, turn on reloading plugins when their file changes (once)
3. Double-click `watch.bat`. It builds the plugin into Studio's local plugins folder as `MBEEE.rbxmx`, and again each time you save a file in `src/`

On other systems: `rokit install`, `wally install`, then `rojo build plugin.project.json --plugin MBEEE.rbxmx --watch`

### Saving as a local plugin

1. Right click the `MBEEE` folder and in the `Save / Export` option select `Save as Local Plugin...`

### Adding new parts

1. Run `tools/ExportPartData.lua` in wos & paste the result into `src/PartData/RawData.json`
2. Save the plugin locally & check the console. It will print out what parts are missing
3. Create new models for the missing parts in studio. Give them the correct names, visuals, & sizes then save them as `.rbxmx` files in `src/Parts/`

### Adding a new compiler version

1. Copy the new compiler into Compilers folder
2. Set `Default` to `false` in old compiler (and make sure its `true` in the new one)
3. Set all Shape MeshPart's `CollisionFidelity` to `Box`
4. Run `tools/compiler_patcher` on correct version

### Updating type definition header

1. Run `FetchLatestDefaultPilotLuau.py`
