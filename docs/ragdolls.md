<p align="right"><a href="../README.md">← Back to README</a></p>

# Dead bodies

Why a dead player falls the way it does here, and why the obvious alternative is wrong in each case. The classes are `GSPlayerRagdolls` (where bodies lie), `GSPlayerRagdoll` (one body), `GSPlayerRagdollRules` (the server's settings), `GSPlayerDeathReactions` / `GSPlayerDeathReaction` (the ways to go down) and `GSPlayerDeath` (one kill's decision).

## What it replaced

Before this, every game here drew a death one of two ways, and both looked wrong. In game-fatal-contact the dead stood where they died until they respawned, upright, a statue; a critical took one limb off as a tumbling box and left the rest standing on one leg. In every other game (zombie-zone, the prop and hide-and-seek games, the minigames) the figure vanished the instant the death arrived. Neither is a body falling down.

## The styles

`GSPlayerRagdollRules.style`, the cvar `sv_ragdoll_style`:

- **ragdoll** (the default): one `RigidBody3D` per part, joined to the torso with `ConeTwistJoint3D`s at the hips, shoulders and neck. Parts are found by name: a mesh or any ancestor up to the figure saying `head`, `torso`/`chest`/`spine`/`hips`, or `arm`/`hand`/`leg`/`foot` with a side (`left`, `right`, `-l`, `-r`). The block characters and the humanoid mounts both match. A mesh that is none of those (a crest, the gun in the hand) rides on the nearest part.
- **stiff**: the whole figure as one rigid body. It still falls over properly, and it is what a figure with no named torso gets (a capsule), because there is nothing to hang limbs off.
- **topple**: no physics at all; a short scripted fall about the edge of the footprint, so it lands lying on the floor rather than half in it. This is the fallback `sv_ragdoll 0` gives: the cheapest body that still lies down, and one that works with no physics world.
- **hide**: the figure disappears, as everything did before.

## The server picks, every client falls

`GSPlayerDeath.decide(reactions, headshot, damage, direction, seed, weapon_def)` runs on the server and gives the reaction id and a seed; the game sends it with its kill message (`write_to(writer)` / `read_from(reader)` over a gs-net writer and reader, duck-typed, about seven bytes, last and optional so an older client reads the rest; or `to_dict()` / `from_dict()`) and every client calls `GSPlayerRagdolls.spawn(figure, death)`. A client never picks.

- **Picking on each client would show different deaths on different screens**: one viewer sees a launch and the next a face plant. The pick is cheap and pure, so the server makes it once.
- **Nothing in a body calls `randf()`.** Its tumble and which way a crumple tips come from the death's seed, so two clients build the same fall. Physics is not bit-exact across machines, and does not need to be: the reaction, the direction and the strength agree, and where a hand ends up differs by centimetres nobody can see.
- **No pose travels.** A client already draws the victim where it is, and the ragdoll is copied from that drawn figure. Sending a pose would cost a snapshot's worth of bytes per death to correct a difference of a few centimetres.

## The reaction rule

`GSPlayerDeathReactions.pick(headshot, power, damage, weapon_named, seed)`:

1. A reaction the weapon names (its def's `params.death_reaction`) wins outright, if the server has not turned it off.
2. Otherwise every reaction with weight above zero whose conditions the kill meets (`needs_headshot`, `needs_power` against `min_power`, `min_damage`) goes into a weighted draw from the seed.
3. Nothing qualifying is `limp`, which always exists.

The stock set: `limp` (4), `headshot_launch` (6, headshots only), `power_launch` (8, weapons with `params.death_power` at least 0.5), `face_plant` (1.5), `crumple` (2.5). With `sv_ragdoll_exaggerate 1` a headshot launches about six times in fourteen; by default every launch reaction has weight 0 (`silence_launches`) and bodies drop under 1.4x gravity. A game adds its own with `add()`; a weapon picks by naming one or by its power. The suite asserts the shares by counting a thousand seeded picks, because a draw that is wrong by a factor of two still picks something every time.

**Weight zero is "off".** `sv_ragdoll_reactions face_plant=0,crumple=0` removes those from the draw, and a weapon naming one falls through to the draw rather than forcing what the server turned off.

## The cvars

`GSPlayerRagdollRules.bind_cvars(add_cvar, FLAG_REPLICATED)` on the server, `follow_cvars(link)` on each client, the same duck-typed shape as GameSpice Combat's: a client draws the bodies, so the client is the one that needs the server's lifetime, cap and style.

| Cvar | Default | What |
| --- | --- | --- |
| `sv_ragdoll` | 1 | 0: no physics, the topple fallback |
| `sv_ragdoll_style` | ragdoll | ragdoll, stiff, topple, hide |
| `sv_ragdoll_time` | 10 | seconds a body lies there before the fade |
| `sv_ragdoll_max` | 8 | most bodies at once (default 8, 0 = unlimited; a browser keeps its own lower local cap) |
| `sv_ragdoll_force` | 1 | multiplies every push and launch; 0 drops bodies where they stood |
| `sv_ragdoll_torque` | 1 | multiplies the spin a fall gets |
| `sv_ragdoll_drive` | 1 | how firmly a skinned body follows its death clip as it starts to fall; 0 is limp from the first step |
| `sv_ragdoll_drive_time` | 0.6 | seconds until that has faded out |
| `sv_ragdoll_exaggerate` | 0 | 1 allows the launch reactions and flips; 0 is a heavy drop with no throw |
| `sv_ragdoll_shootable` | 0 | 1 lets `GSPlayerRagdolls.shoot` push a lying body |
| `sv_ragdoll_weapon_drop` | 1 | the dead player's weapon drops as a short-lived prop (`GSPlayerRagdolls.drop_prop`) |
| `sv_ragdoll_weapon_time` | 8 | seconds a dropped weapon lies |
| `sv_ragdoll_reactions` | (stock) | `id=weight,...`; 0 turns one off |

## The cap

The server's `max_count` and the machine's `local_cap` (`default_local_cap()`: four on a machine without threads or a phone, so a browser tab, which simulates on its one thread; 0, no local limit, elsewhere), the lower; 0 on either side is no limit from that side, so `sv_ragdoll_max 0` on a desktop keeps every body until it fades. Times and scales have a floor (a negative is refused with a warning, not clamped) and no ceiling. **The oldest body fades out quickly to make room, rather than the new one not appearing**, because the new one is the death somebody is looking at. Bodies that are fading do not count.

A settled body is frozen (`freeze_mode = STATIC`), which is what makes eight bodies on a floor cost nothing; one still moving after `max_sim_time` (wedged, jittering against a wall) is frozen anyway.

With GameSpice Sim, `GSSimRagdollYard` ticks and draws the bodies of a `GSPlayerRagdolls` itself, so a yard-held body's own `_physics_process` and `_process` are off. `set_physics_process(false)` from outside therefore does not hold such a body still: set `GSPlayerRagdoll.yarded = false` first. Without GameSpice Sim a body only waits out its life and is freed: its passes, bones, topple and fade are native.

## Not through the floor

- **Continuous collision on every part**: a launched head moves a metre in a frame.
- **No box thinner than 8 cm**: a flat shape tunnels into a floor even with CCD.
- **No part of one body collides with another.** Blocks that overlap at a shoulder push apart on the first step, which is the exploding-ragdoll bug; the joints' limits keep limbs out of the torso instead.
- **Nothing collides with a body** (layer 0, mask the world's): no player trips on a corpse and no shot stops in one, so a body cannot change a match.

## A plank is one body, not tight joints

The face plant has to go over forward, stiff at first, and go limp on the way down. The obvious way is to build the jointed body with joints a few degrees wide and widen them on landing. **On a hard landing five cone limits that tight threw the test figure a hundred metres**, with or without the widening. So the face plant is built as one rigid piece, rotated about the point under its toes, and `_become_jointed()` swaps in the jointed body where it is, moving as it moved, once it has tipped about 22 degrees (`PLANK_LET_GO_UP`), or when it lands if that comes first. Held until it landed, it fell as a statue in the pose of the clip it died in, one leg in the air, for most of a second; held to 50 degrees it still stood stiff on its toes for 0.57 s, against 0.25 s at 22 (`examples/ragdoll_start_checks.gd`).

**No limb or head turns faster than 10 rad/s** (`SPIN_CEILING` in gs-sim's ragdoll yard, set before each step; a joint can push one tick above it), 18 in the first 0.4 s (`LIMB_SPIN_START_CEILING`, `LIMB_SPIN_FREE_SECONDS`): a body born overlapping a wall is thrown out of it by those spins, and held at 10 from the start its arm stayed through the wall. The floor and the joints spun light parts at 30 to 39 rad/s, which reads as a twitch. More angular damping did not lower those peaks and left bodies jittering until `max_sim_time`; ceilings of 9 and 6 jittered too. The same reason keeps `looseness` near 1 for every stock reaction.

**The plank is a column and spins undamped until it lets go.** A skinned person's one piece is boxed round its head, body and legs only (`_carry_bones(..., column)`), never the arms, what the hands hold or the skinned mesh's rest-pose bounds, and its angular damping is 0 until it lands. With either missing, a person holding a gun out was a box as deep as it was wide and the plank stood back up; `ragdoll_selftest` face-plants an armed person. [history](history.md)

**What a hand holds is drawn, not collided.** Once a skinned part has its posed points, its box is those points alone: a gun, a hat or a shield copied onto the part rides it and never widens the box. Boxed round a pistol, a hunter's arm propped the body up on its knees for good; `ragdoll_selftest` drops an armed person limp and fails on the old code.

A one-piece body has "landed" only when it is lying down (its up axis well off vertical): it starts standing on its own feet, and a contact report from its toes is not the face hitting the ground. Nor can it wait for a new contact: its toes never leave the floor it falls onto, so on one big floor body no contact is ever reported again; `_watch_motion` lands it when it is lying (up axis within about 17 degrees of flat), touching something and was moving at `land_speed`.

## Sounds

A reaction names a `start_sound` (the launches' whoosh) and a `land_sound` (a thud, the face plant's smack, a crumple's slump), played once, where and when the head or torso first hits something at `land_speed` or more. The bodies emit them; `GSPlayerRagdolls.sound_fn` (GameSpice Audio's `play_at` fits) or its `sound` signal hand them to the game. The files are Kenney's CC0 impact and foley sounds in `addons/gs_player_char/death/sounds/` (credited in its `CREDITS.md`), described by `GSPlayerDeathSounds.rows()` as plain data, because this addon does not depend on GameSpice Audio. The start sound is emitted deferred, since whoever built the body connects after `build` returns.

## The fade

After `sv_ragdoll_time` a body shrinks about one point on the floor under it and frees itself. **Not `GeometryInstance3D.transparency` alone**: the compatibility renderer, which every web client uses, ignores it, and a body that stays solid until it vanishes is exactly the pop the fade is for. It is set as well, for the renderers that honour it. One point for every part, so the parts close in together rather than each shrinking about its own middle and drifting apart, which is what the first version did.

## A skinned body

A figure drawn by a skeleton (the family's people, game-zombie-zone's zombies) falls through the same code as a body of rigid meshes. `GSPlayerRagdoll.build` finds the skinned meshes (`skinned_meshes`), copies their skeleton as it is posed, with copies of the meshes on it, and builds the same parts with the same joints, plus knees and elbows, pushes, settling, cap and fade. The difference is what a part carries: bones, each with its offset from the part, and after every step the copied skeleton's bones are put where their parts are (`_pose_bones`, parents first). A bone takes the role of its name (`role_of_name`: `UpperArm.L` is the left arm, `Foot.R` the right leg) or its parent's; a part's box is laid along the limb, from where it joins the torso to the middle of its vertices (each vertex by the bone that moves it most, the outer tenth trimmed so a spike of hair is not what it lands on). Anything else on the figure (a gun on a hand bone) is copied as a mesh and rides on the nearest part.

**One path, not `PhysicalBoneSimulator3D`.** A physical-bone ragdoll is a second ragdoll with its own joints, its own limits and its own tuning, and none of what was tuned here would carry over: the plank that becomes jointed only when the face lands, the crumple's fold, the launches. Driving bones from the existing parts gives a skinned body every reaction exactly as tuned, the cap and the frozen settle that make eight bodies cost nothing, `sv_ragdoll 0`'s topple (the bones follow the toppling piece), and the fade (the copied skeleton's node shrinks about the floor point, which shrinks the skin, and works on the compatibility renderer). The cost is the same as a block body's order: ten rigid bodies, not one per bone.

**A part's points are an `Array`, not a `PackedVector3Array`.** A packed array is a value: appending to one read out of a dictionary appends to a copy, and the first version built every box empty.

**Knees and elbows.** A skinned arm or leg is two parts with a hinge between them (`gs_player_ragdoll_limbs.gd`), so a skinned body is ten parts and nine joints where a block body is six and five. A knee folds back to 115 degrees and an elbow forward to 145, neither past straight. A skeleton whose bones do not name a lower limb keeps whole ones, and `GSPlayerRagdoll.bend = false` turns the split off.

**Slippery arms.** A runner shot with a gun in hand folds over its arms, and arms that grip the floor can hold the chest off it. A hinged arm has a friction of 0.1 (`GSPlayerRagdoll.arm_friction`); every other part, and a block figure's whole arms, keep 0.9. The gain is small: with the brake below, 13 of 720 such deaths lay propped above 0.42 m against 24 before, and the count moves by several between two places at one setting, so the suite prints it and checks the friction instead.

**A wall that faces away holds a body poorly.** Map collision is one-sided, so against such a wall no contact pushes back. The wall pass follows each part's centre, and the reach pass looks along each limb to both ends, and to every corner of the trunk, the head and any limb over 0.2 m thick (`THICK`), and pushes the part back where one reaches through. Each step looks at half the ends and the next at the other half, because these rays are most of what a falling body costs. Of 60 bodies dying at one, those more than 15 cm past it fell from 54 to 28 skinned (worst 0.74 to 0.29 m) and from 45 to 18 block (worst 0.79 to 0.75 m). The head is as wide as it is long: with only its long axis looked at it lay half its width past the wall, most of the bodies still counted. Looking across it too took 60 bodies from 42 and 32 past to 17 and 16 (two sets of turns). The middles of the faces still left the corners of a turned trunk or head through the wall, so those parts are looked at corner by corner, and so is a thick limb: a block body's arm is 0.27 m through, and its corner stood past the face with both ends clear. A thin limb's width is not looked at. The joint pass then brings every part back to the one it hangs from; where the wall holds the hanging part, all the rest of the body comes to it, since moving only the part above opened that part's other joints. `GSPlayerRagdoll.reach = false` turns it off.

**A brake on the hinges.** The engine's hinge pushes back only once a step has ended past its stop, and a struck forearm can turn 50 degrees in one step, so elbows and knees flicked the wrong way. Before each step the hinge brake slows a lower limb that would pass its stop, starting 8 degrees short of straight, and a limb is harder to turn than its box (`LIMB_INERTIA`, below). Over 720 such deaths, the elbows that ever went 15 degrees past straight fell from 343 of 1440 to 86, the knees from 108 to 1, and the frames spent there from 950 to 147. What is left is an elbow for a frame or two. `GSPlayerRagdoll.brake = false` turns the brake and a lower limb's extra inertia off.

**A landing twitched.** Two causes, neither in the drive. A thin arm's box is so easy to turn that one contact spun it past 24 rad/s, so every limb is four times as hard to turn as its box (`LIMB_INERTIA`). And the engine closes 0.3 of a cone joint's excess in one step, which threw an arm 5 degrees outside its 95 degree cone about 25 degrees back in; it now closes 0.1 (`CONE_BIAS`), so a limb goes a little further past its cone and comes back slowly. A brake or spin cap before the step cannot remove either: the solver adds the spin inside the step.

**A leg starts inside its cone.** A hip's cone is centred 25 degrees forward of the spine (`HIP_REST_DEG`), not on the pose the leg died in, and a leg caught mid-stride could begin outside it. The engine closes such a gap in one step: that spun the trunk at about 50 rad/s and threw the head off its neck, by 1.63 m in a real match. The centre now moves toward the rest angle only as far as leaves the leg within 85% of its span (`CONE_START`). `GSPlayerRagdoll.start_inside = false` is the old start; `examples/ragdoll_start_checks.gd` runs both.

**It falls out of its stride.** At death `GSHumanoidFigure.bone_speeds()` reads how fast each bone was moving in the clip that played, and each part starts with that on top of the body's own velocity and the shot's.

**It starts as an animation.** A body with no pose to go to falls like a jointed doll. `gs_player_ragdoll_drive.gd` turns each joint toward the reaction's clip (`GSPlayerDeathReaction.clip`, `clip_from`, `clip_rate`): `limp`, `headshot_launch` and `power_launch` play `ual_knockback`, `crumple` plays `ual_death` from 0.55 s. The drive fades over `sv_ragdoll_drive_time`, faster once the body lands. It only turns parts against each other, sharing the change by inertia, so the shot's push and the stride's speed stay as they were. A `face_plant` has no clip: it is one stiff piece until it has tipped. `sv_ragdoll_drive 0`, or `GSPlayerRagdoll.clip_drive = false` on one machine, turns it off.

**Off the ground.** The first version spun the trunk alone, held the joints to the death clip and damped every part, so a body shot in a jump glided on upright, frozen in its stride. A body more than 0.5 m up, or thrown by an exaggerated launch, now turns as one with its limbs trailing, with no clip and little damping until it lands (`gs_player_ragdoll_air.gd`). Its turn comes from its own flight time, so it meets the floor lying: a fixed rate made a long launch a somersault and a short drop a landing on its feet. Killed above the floor, that time ends when its feet are down, not its middle, and the limbs keep most of the turn (`AIR_TRAIL`): with less, the shins hung under a body that had gone over and landed first. It goes over the way it travels; tipped against it, the feet dug in and threw it back up to sit. A crumple or face plant needs a floor, so there it falls limp. Such a body also lands harder than one that dies standing: a hand or shin that met the floor first was spun past 40 rad/s within the step, inside its cone, so neither `cone_brake` nor a softer `CONE_BIAS` changed it. Its limbs are six times harder to turn (`air_weight`), and swing as far from the trunk as before; more than six threw rarer, worse spins, and from 6 m about one body in seventy still twitches. `GSPlayerRagdoll.air_weight = 1.0` is the old landing, which `examples/ragdoll_stretch_checks.gd` runs too. `GSPlayerRagdoll.air_loose = false` is the old fall; `examples/ragdoll_air_checks.gd` runs both, and `tools/ragdoll_air_strip.gd` draws both.

**A lost limb.** `GSPlayerBodyBreak` shrinks a lost limb's bones to a thousandth. Those bones build no part, box or joint and are not reset to full size by the stride's motion, so nothing unseen drags on the body.

**Eased out of the floor.** A leg's box holds every point of the foot, so at death its corners can start up to 16 cm under the floor. The engine took back most of that depth each step, which turned shins at up to 50 rad/s in the first tenth of a second: the fall began with a jerk. That push moves the part without showing in its reported velocity, so no brake here could see it. Each box of a body that dies standing now takes back 0.1 of the depth a step (`GSPlayerRagdoll.contact_ease`, `Shape3D.custom_solver_bias`). A body killed off the ground keeps the engine's push: it starts clear of the floor, and eased, a fall from 0.6 m turned the head at 26 rad/s instead of 24. Over 48 falls the change in a joint's drawn turn from step to step, between 0.02 and 0.1 s, fell from 6.5-8.0 to 2.0-3.1 rad/s; bodies rest as before, a corner at most 3 cm deeper. In a Fatal Contact match (63 deaths running or standing, half with each push) the sharpest change fell from 34.6 to 25.6 rad/s and the rms over the first 0.8 s from 5.5 to 4.2; most of what is left comes as the limbs meet the floor, 0.2-0.6 s in. Measure it from the parts' transforms, not `angular_velocity`. `GSPlayerRagdoll.contact_ease = 0` is the old push (`examples/ragdoll_ease_checks.gd`).

**Drawn between physics steps.** The parts move once a physics tick; `gs_player_ragdoll_smooth.gd` draws the bones and any rigid mesh between the last two steps on every frame, and stops when the body settles. `GSPlayerRagdoll.smooth = false` turns it off. It draws one tick behind the parts, so read a part, not a bone, for where the body is.

**The first drawn frame.** Drawing between steps needs a last step, and a body has none when it dies, nor when a face plant goes from one piece to eleven: it was drawn still for a step and then jumped. `_start_steps` gives it one, from the speed each part has (or from the last step of the one piece), and a dying body is drawn one step ahead (`LEAD`), a lead it loses over its first eight steps. `GSPlayerRagdoll.seeded = false` holds it still again. GameSpice Sim keeps the steps from its API 91 (`GSSimRagdollPose.seed_between`); with an older library the script keeps them.

**A waist.** A skinned trunk is two parts, chest and hips (`gs_player_ragdoll_joints.gd`): the pelvis and what hangs from it, the legs included, is joined to the chest where the spine leaves it, so the trunk bends. That makes eleven parts and ten joints; a skeleton with no hips or pelvis bone below a chest one keeps a whole trunk. It was off until API level 169, when no limit passed `ragdoll_limb_checks`' 240 falls; with the cone brake and `CONE_BIAS` it does. The death clip's drive turns both halves. `GSPlayerRagdoll.waist = false` is the stiff trunk.

**A brake on the cones.** A cone joint, like a hinge, pushes back only once a step has ended outside it, so a hard landing swung parts far past their limits and the engine threw them back. Before each step the cone brake takes off the speed that would carry a part past 0.9 of its swing or twist, and turns one already out back at no more than 5 rad/s. The waist is left to the engine: the brake slows only the child, and at the waist that is the pelvis with both legs on it, so braking it spun the head and arms to 40 rad/s on a landing. `GSPlayerRagdoll.cone_brake = false` turns it off. Both have been on since API level 169.

## Looking at one

No assertion says whether a fall looks right. A frame sequence does (`tools/people_sheet.gd --ragdoll` draws a skinned one with each reaction, the camera following the body): build a figure, `spawn` it with each reaction, and save frames at 0, 0.1, 0.2, 0.35, 0.5, 0.75, 1, 1.5, 2.5 and 4 seconds under `xvfb-run` (not `--headless`, which renders nothing), then look at them as a contact sheet. Every tuning number in the stock reactions came from doing that.

## What it does not do

No knees or elbows on a block figure: each limb is one mesh, so it bends at the hip and shoulder only. No hands or feet of their own on any figure, and no waist on a block one.
A face plant's spin is topped up (to 1.6 rad/s, for at most a second) until the plank is past its tipping angle: at 20 m/s2 gravity a box flush on the floor loses the single shove to contact and stood back up; `_keep_tipping` in `gs_player_ragdoll.gd`, covered by the ragdoll selftest's gravity-20 sweep.

A plank that stops on its feet before it lies down (still for `PLANK_STALL_SECONDS`, upright past the landing test) is leaning on something, a table edge at hip height or a wall, and lets go there: it becomes the jointed body as it would on landing and slumps off the edge. Pushing harder cannot fix that case (its weight is already past the toes), and freezing it left a dead body standing at 30 degrees against furniture at table height on game-murder-mystery's CI. The same sweep drops eight people onto a table edge.
