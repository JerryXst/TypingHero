# TypingHero

TypingHero is a Godot 4.5 2D typing combat MVP. The screen is split into three columns:

- Left: type skill words to trigger temporary buffs or instant effects.
- Center: defend the base while enemies advance down the battlefield.
- Right: type weapon words to switch weapons for 10 seconds.

## Current Version

`0.1.0-web-mvp`

This version targets a Web playable build for itch.io-style distribution.

## How To Play

- Type letters A-Z to build the current input.
- Press Backspace to edit the current input.
- Press Esc or the Pause button to pause.
- Complete a word in the left column to activate a skill.
- Complete a word in the right column to equip a weapon.
- Stop enemies before they reach the bottom of the battlefield.

## Skills

- `FLAME`: increases damage and causes death splash damage while active.
- `ICE`: freezes all visible enemies for 5 seconds.
- `HEAL`: instantly restores 20 base HP.
- `SHIELD`: blocks base damage while active.
- `SPEED`: doubles fire rate while active.
- `POWER`: doubles damage while active.

## Weapons

- `PISTOL`: default balanced weapon.
- `RIFLE`: high fire rate and stronger bullets.
- `SMG`: very high fire rate, lower damage.
- `SHOTGUN`: short-range high knockback shot.
- `SNIPER`: long-range projectile with decaying penetration.
- `LASER`: instant beam that hits enemies in a line.
- `ROCKET`: slow explosive projectile.
- `GRENADE`: explosive projectile with a larger splash radius.

## Development

Open this directory in Godot 4.5:

```bash
/Users/jerryxst/code/TypingHero/typehero
```

The real project repository is the `typehero` directory. The parent `TypingHero` directory only contains a gitlink wrapper and should not be treated as the Godot project root.

## Export

A Web export preset is included in `export_presets.cfg`. The intended output path is:

```bash
../build/web/index.html
```

If Godot CLI is installed, export with:

```bash
godot --headless --path . --export-release Web ../build/web/index.html
```

If the CLI is not installed, use Godot Editor: Project > Export > Web > Export Project.

## Release Checklist

- Start a run and verify enemies, skill words, and weapon words spawn.
- Verify all six skills activate and deactivate correctly.
- Verify all eight weapons can damage enemies.
- Verify Pause, Resume, Game Over, Restart, and Back to Menu.
- Export Web build and test it in a browser before uploading.
