[![Player Char - GameSpice addon](https://raw.githubusercontent.com/gamespice-platform/player-char/main/docs/banner.png)](https://moddingcommunity.com/a/38-gs-player-character)

What a player looks like. It has four parts in one addon:

Requires Godot 4.7+.

| Part | What it gives you |
| --- | --- |
| Character | Body metrics (height, eye height, crouch height, radius, hitbox scale), a customisation document a server can validate without loading art, and a catalogue. |
| 3D model | A rig with named mounts and a plan of what goes in them. |
| 2D sprite | A sprite sheet with layered overlays on one grid, and facing. |
| Animation | A locomotion state machine that serves both 3D and 2D. |

It also includes ragdolls and death reactions, and a ready-made set of animated humanoid people. Neither drawing part loads anything until a catalogue points it at content.

## Install / Getting started

1. Copy `addons/gs_player_char/`, `addons/gs_player/`, `addons/gs_animation/` and `addons/gs_core/` into your project.
2. Enable all four in *Project > Project Settings > Plugins*.

```bash
git clone https://github.com/gamespice-platform/player-char
cp -r player-char/addons/gs_player_char your-project/addons/   # then enable the plugin (copy gs_player, gs_animation and gs_core too)
```

Needs Godot 4.7+.

## What it does

| Feature | State |
| --- | --- |
| Body metrics and a server-validated customisation document | Works |
| 3D model rig with named mounts | Works |
| 2D sprite sheets with layered overlays and facing | Works |
| Locomotion state machine for 3D and 2D | Works |
| Ragdolls and death reactions (`sv_ragdoll*` cvars) | Works |
| Ready-made animated humanoid people | Works, see `docs/people.md` |
| Gibbable avatars | Documented in `docs/gibbable-avatars.md`; not covered in this README |

## Body metrics

One `GSPlayerCharDef` holds the numbers that must agree: height (collision capsule), eye height (camera and muzzle), crouch height and radius. `GSPlayerChar` sizes the body from it.

```gdscript
var ch := GSPlayerChar.new()
ch.catalogue = GSPlayerCharCatalogue.three_builds()
player.add_child(ch)

ch.set_char(&"heavy")     # the capsule resizes with the model
ch.set_crouched(true)
ch.eye_height()           # used by the camera, the muzzle and the trace
```

`validate()` rejects a crouch taller than standing and eyes above the head.

## Customisation

`GSPlayerCharLook` is slot choices plus tint colours. `look.validate(def)` checks that slots and options exist and that there are no more colours than channels, and it loads no art. Use it at the trust boundary. `conform()` instead drops illegal parts and keeps the rest, for loading a saved character after an item was retired. `fill_defaults()` completes a look.

## 3D model

```gdscript
var plan := GSPlayerModelBuilder.plan(model_def, look)
GSPlayerModelBuilder.apply(plan, rig, placeholder)
```

Planning works from ids only, so a dedicated server can plan without holding any content. `GSPlayerModelVisual` only rebuilds when the chosen scenes change, not on a tint or stance change. Tints are per-instance shader parameters, so two players wearing the same part do not recolour each other. `GSPlayerModelCatalogue.humanoid()` defines nine mount names: `head`, `face`, `chest`, `back`, `waist`, `left_hand`, `right_hand`, `left_foot`, `right_foot`.

## 2D sprite

A sheet is a grid: a row is a state, a direction offsets the row, a column is a frame. Overlays must be cut on the base's grid. `GSPlayerSpriteFacing.resolve(angle, count, mirror)` returns the row offset and whether to flip.

## Animation

```
GSPlayerAnimDriver           anim_set = GSPlayerAnimSet.locomotion()
  GSPlayerAnimPlayerSink     3D: drives an AnimationPlayer
  GSPlayerAnimSpriteSink     2D: calls set_row / set_frame
```

`GSPlayerAnimState.advance(motion, delta)` reads no node, clock or input, so a server can run the same state machine as a client. It uses two speed thresholds (hysteresis) so walk and run do not flicker, and a short air grace time so stairs do not trigger jump animations. Clip events come from the clip's own timeline, as fractions, so one clip serves a rig and a sheet.

## Ragdolls and deaths

![Three people going down as ragdolls, each row one death read left to right](https://raw.githubusercontent.com/gamespice-platform/player-char/main/docs/img/ragdoll.jpg)

```gdscript
var yard := GSPlayerRagdolls.new()     # one per world, on a client
yard.rules.follow_cvars(link)
world.add_child(yard)

# server, on a kill:
var death := GSPlayerDeath.decide(reactions, headshot, damage, direction, seed, weapon_def)
kill_message.merge(death.to_dict())

# every client, on that message:
yard.spawn(victim_figure, GSPlayerDeath.from_dict(kill_message), victim_velocity)
```

The server picks the reaction and sends it with the kill, so every screen shows the same fall. Stock reactions: plain fall, headshot throw, powerful-weapon carry (`params.death_reaction` or `params.death_power` in a weapon def), face plant and crumple. A game can add more.

| Server setting | Meaning |
| --- | --- |
| `sv_ragdoll` | Ragdolls on or off. |
| `sv_ragdoll_style` | Physics ragdoll, one stiff piece, scripted fall, or none. |
| `sv_ragdoll_time` | How long a ragdoll lasts before fading. |
| `sv_ragdoll_max` | How many ragdolls at once (default 8, 0 = unlimited; the oldest is removed first). Each machine also has its own cap: unlimited on desktop, 4 on mobile or without threads. |
| `sv_ragdoll_force`, `sv_ragdoll_torque` | How hard shots push bodies. |
| `sv_ragdoll_reactions` | Which reactions are allowed, with weights. |

See [docs/ragdolls.md](docs/ragdolls.md).

## People

![The same four bodies wearing sixteen colour looks](https://raw.githubusercontent.com/gamespice-platform/player-char/main/docs/img/looks.jpg)

![The starter emotes, poses and gestures on one person](https://raw.githubusercontent.com/gamespice-platform/player-char/main/docs/img/actions.jpg)

```gdscript
var look := GSHumanoidLook.from_site(site_avatar)   # or GSHumanoidLook.stock(hash(player_id))
var person := GSHumanoidFigure.new()
world.add_child(person)
person.build(look.with_side(team_colour, 0.6), 1.8)

# every frame:
person.set_motion({"on_floor": on_floor, "vertical": velocity.y, "crouched": crouched})
person.set_hold(GSHumanoidFigure.Hold.GUN)
person.pose(drawn_position, yaw, ground_speed)
```

Four animated people on one rig, coloured by a look (body, skin, hair, top, bottom). The figure picks idle, walk, run, crouch, jump, fall, swim, climb, sit and death clips from how the player moves, holds a gun with aim, and plays gestures on the upper body. See [docs/people.md](docs/people.md).

## Used by

### Zee's Games

Zee's Games is a collection of games I made on GameSpice, for demonstration and for fun. They show what the platform can do, and they run on live servers you can join. Anybody can create games on GameSpice, and each addon is its own repository and can be used separately from the games and from the rest of GameSpice.

All fourteen games vendor it:

- [Fatal Contact](https://zeesgames.com/fatal-contact)
- [Airdrift](https://zeesgames.com/airdrift)
- [Playlot](https://zeesgames.com/playlot)
- [Hungario](https://zeesgames.com/hungario)
- [Buses From Hell](https://zeesgames.com/buses-from-hell)
- [Smash Copter](https://zeesgames.com/smash-copter)
- [Zombie Zone](https://zeesgames.com/zombie-zone)
- [Hide n Seek](https://zeesgames.com/hide-n-seek)
- [Prop Hunt](https://zeesgames.com/prop-hunt)
- [Murder Mystery](https://zeesgames.com/murder-mystery)
- [Deathrun](https://zeesgames.com/deathrun)
- [Wipeout](https://zeesgames.com/wipeout)
- [Dangerous Delivery](https://zeesgames.com/dangerous-delivery)
- [Look At Me](https://zeesgames.com/look-at-me)

The whole collection is at [zeesgames.com](https://zeesgames.com).

## Credits

| Asset | Author / source | License |
| --- | --- | --- |
| The four survivors (Matt, Lis, Sam, Shaun) and their clips, plus the zombie crawl, in `addons/gs_player_char/people/` (rebuilt by `tools/build_people.py`) | [Zombie Apocalypse Kit](https://quaternius.com/packs/zombieapocalypsekit.html) by [Quaternius](https://quaternius.com) | CC0 1.0 |
| Seated idle (`Sitting_Idle_Loop`), sprint and slide clips in `people/people_ual.res` | [Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html) by Quaternius ([itch.io](https://quaternius.itch.io/universal-animation-library)) | CC0 1.0 |
| `wave` and `yes` gestures | Zombie Apocalypse Kit by Quaternius | CC0 1.0 |
| Death sounds in `addons/gs_player_char/death/sounds/` | [Kenney](https://www.kenney.nl) (Impact Sounds, Foley Sounds) | CC0 1.0 |

The other gestures are generated in code. Per-file details: `addons/gs_player_char/people/CREDITS.md` and `addons/gs_player_char/death/sounds/CREDITS.md`.

More: [docs/design.md](docs/design.md), [docs/history.md](docs/history.md).

## Documentation

- [`docs/design.md`](docs/design.md): design.
- [`docs/people.md`](docs/people.md): the ready-made people.
- [`docs/ragdolls.md`](docs/ragdolls.md): dead bodies.
- [`docs/avatar-prep.md`](docs/avatar-prep.md): preparing app-specific avatars for 64 players.
- [`docs/kenney-characters.md`](docs/kenney-characters.md): Kenney's animated characters.
- [`docs/gibbable-avatars.md`](docs/gibbable-avatars.md): What an avatar must supply so Fatal Contact (FC) can take its limbs off like it does for the family's own people, and how to make that automatic...
- [`docs/history.md`](docs/history.md): Decisions and bugs worth recognising if they come back.

## Status

GameSpice is still a big work in progress and in active development. A lot of it works, but it is not ready yet.

GameSpice and the games built on it are now over 1.5 million lines of code as a whole. There is a lot to it, and that is a big part of why things take time. It is developed by one person right now, [gamemann](https://github.com/gamemann).

Expect rough edges and breaking changes. No dates are promised. Report problems on the [issue tracker](https://github.com/gamespice-platform/player-char/issues).

## Licence

MIT licence, see [LICENSE](LICENSE). The only closed part of the [**GameSpice**](https://gamespice.net) platform is the web back end; you can use your own instead of GameSpice's.
