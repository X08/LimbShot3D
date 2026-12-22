# LimbShot3D (Godot 4.7) - by X08 Games

First-person, Counter-Strike-style bot arena with location-based limb damage.
Open `project.godot` in Godot 4.7 (tested on 4.7.2) and press F5. Everything is built in code, no assets.

## Controls
WASD move, Shift walk (half speed, steadier aim) (slower, steadier), Space jump, Ctrl (or C) toggle crouch, mouse aim, LMB fire,
RMB hold to aim down sights (zoom, tighter spread, slower), R reload (restart round when dead), Q bandage,
1 rifle, 2 pistol, Z toggle the damage-zone overlay on bots, Esc pause menu.

## Multiplayer (online, up to 8 players)
Title screen: **Host a game** or **Join** by IP. Host picks a UDP port (default 24565). Friends on the same network or a VPN
(Tailscale, ZeroTier, Radmin...) just type the host's IP. Over the internet the host must forward that UDP port to their PC;
the "Try to open the port on my router (UPnP)" box attempts it automatically if the router allows it.
The **lobby** shows the players and the rules the host controls: rounds per game (default 5), round length, kill limit,
respawn delay (default 5 s), damage multiplier and bleed speed. When the last round ends the game shows the final standings
and returns everyone to the lobby by itself. Nobody can join while a game is running.
Online is free-for-all deathmatch: a round ends at the kill limit or when time runs out; most kills wins the round.
Tab shows the scoreboard. Each player simulates their own character and shots are judged on the shooter's machine against
what they see, so hits feel fair at normal ping; this is built for friends, not for cheat-proof play. No bots online.

## Ragdolls and death camera
A disabled arm or leg goes limp as a jointed physical limb that flops and drags with the body. On death the whole body becomes
a ragdoll, shoved along the bullet's direction. The camera swings out to a third-person orbit around the body (mouse to orbit)
with a 5 second respawn countdown (singleplayer: R skips it).

## Setup screen
Shown on launch before anything starts: bots per round (1-12), optional "add one bot every round", main hand, sensitivity, FOV,
volume, health bars, hit feed, and the debug damage/bleed sliders and invincibility. START begins round 1. The same panel
opens as the pause menu with Esc (bot count applies to the next round).

## Hit feed
Top right. Every hit you land (`>`) or take (`< YOU`): zone, body part (upper/lower for limbs), hp removed, the maths
(zone base x weapon multiplier x debug slider), hp the part has left, and DISABLED / FATAL / HEADSHOT / HELMET.

## Pause menu (Esc)
Pauses the whole game. Mouse sensitivity, vertical FOV, master volume, main hand (Right/Left), enemy health bars on/off,
then a Debug block: damage dealt (0.1-5x, sets time to kill), damage taken (0.1-5x), bleed speed (0-5x), invincibility.
Resume, Restart round, Quit. Sensitivity, FOV, volume, hand and bars are saved to `user://limbshooter_settings.cfg`;
the debug values reset every launch. Sensitivity scales down automatically while zoomed.
Headshots stay one-hit kills regardless of the damage sliders (they scale limb and torso damage).

## Audio
The included `audio/gunshot.mp3` and `audio/reload.mp3` are your uploaded files (the shot trimmed to 2.5 s so rapid fire doesn't pile up tails). Replace them by dropping files into `audio/` (res://audio/): `gunshot.wav|ogg|mp3`, `reload.*`, and optionally `pistol.*`
(without it the gunshot is reused, pitched up). Without files, synthesized placeholders play.
Footsteps: `audio/steps/step01.wav`... (your recording split into 12 single steps) are played at random, one per footfall, for you, bots and other players. Walking (Shift) and crouching are quieter, and steps carry about 45 m.
Sounds are positional (AudioStreamPlayer3D, inverse-distance falloff): bots' shots and reloads are heard from where they are.
Tune falloff in `scripts/sfx.gd` (`unit_size`, `max_distance`).

## Health bars
Each visible bot shows a 10-chunk blood bar. Chunks vanish as it bleeds: dark red shows what was just lost, the chunk being
drained pulses, the bar goes grey when the bot passes out and disappears on death. Fades out beyond 40 m. Bots are only
labelled when you have line of sight.

## Damage model
- Hitscan. Every body has 6 parts with hp: head (sphere), torso, 2 arms, 2 legs. Arms and legs are two capsules each
  (upper arm + forearm joined at the elbow, thigh + shin joined at the knee); both segments count as the same limb.
  Shots are tested against them analytically. Arms use two-bone IK to the gun, so elbows follow the aim.
- Left-handed: the main hand option mirrors your viewmodel and HUD doll; about 15% of bots are left-handed.
- The zone depends on how close your line of fire passes to the limb's centre line (and its middle):
  RED (centre half) = 100 dmg, YELLOW = 50, GREEN (graze) = 18, times weapon multiplier. Parts have 100 hp.
  Press Z: bots are painted with the zones as seen from your eye, so you can see where to aim.
- Limbs: RED disables at once, two YELLOW disable, grazes add up. Head: face = kill, upper head = helmet, shot stopped.
  Torso RED = dead.
- Leg down: target drops to a knee, then limps (42% speed, random trips). Both legs: crawls (15%).
- Main arm down: gun goes to the off hand (swap delay, 2.4x spread, slower fire/reload). The rifle needs both arms,
  so losing either drops you to the pistol. Both arms down: cannot shoot.
- LIFE is one pool shared by damage and bleeding: every hit costs life (0.2 per damage point applied) and bleeding drains it too. Per-limb HP only tracks limb condition. Default bleed multiplier is 3x (menu slider 0-6).
- Bleeding starts when total damage passes 60. Life below 45: blur, vignette, slow heavy blinks, camera sway,
  stumbling. Below 12 you pass out. Zero = dead. Bandage (Q, 2.2s) stops bleeding.
- Bots use the same rules and the same body, so they limp, swap hands, crawl and bleed out too.
- Weapons: rifle (auto, climbing spray) and pistol (semi-auto). Spread grows when moving, jumping, hurt or dizzy;
  the crosshair gap shows the real spread.

## Where to tweak
`scripts/body.gd` top: ZONE_LIMITS, AXIAL_W, ZONE_DAMAGE, PARTS (sizes), WEAPONS, BLEED_*, PASSOUT_BLOOD.
(If you change ZONE_LIMITS / AXIAL_W, mirror them in `shaders/zones.gdshader`.)
`scripts/enemy.gd` bot AI, `scripts/level.gd` map (the BOXES list), `scripts/main.gd` rounds + hit resolution + screen effects.

## Tests
    godot --headless --path . --script res://tests/selftest.gd
(`ragdoll.gd` tests the ragdoll; `mp_host.gd` + `mp_client.gd` run together as two processes and play a full online game.) (Set env var `LIMB_SKIP_SETUP=1` to skip the setup screen in tests.) (`features.gd`, `features2.gd` and `lineup.gd` need a renderer, e.g. `xvfb-run godot --path . --rendering-driver opengl3 --script ...`)


## Camera / body (latest)
- Menu > Camera: Head (eye position) or Bodycam (chest mounted). Your own torso and legs are visible when looking down; head, arms and guns are hidden from your camera (render layer 3).
- One leg disabled: you hop on the good leg (physical hops, camera bob, model leans and pose changes).
- Reload and footstep sounds are quieter; bots are less accurate (slower reaction, wider aim noise, shorter bursts).

## Joining tips
The IP box accepts `1.2.3.4`, `1.2.3.4:24565`, `udp://1.2.3.4:24565` or a hostname; spaces are removed. The host must forward UDP port 24565 (or use the UPnP option, or a VPN like Tailscale/ZeroTier). Error 20 (ERR_CANT_CREATE) means the address text could not be turned into a connection; it now shows a clear message instead.

## Latest additions
- **Bandage (Q)**: first-person animation of winding cloth around your forearm, turn by turn, 2.2 s.
- **Enemy health bars** only show for 1 second after you hit that enemy.
- **Spawn protection**: 2 s after every spawn/respawn (ends early if you fire). HUD shows the countdown.
- **Round break 10 s, end-of-game screen 30 s** (multiplayer).
- **Weapons**: base damage is 60% of before. The rifle fires 3-round bursts (each round has its own recoil, 0.38 s pause, hold LMB to repeat). The pistol is now a scoped pistol: RMB zooms about 3.3x through a scope overlay with a tighter spread.
- **Smoke grenades (G)**: 2 per life. Fuse about 1.7 s, the cloud lasts 15 s and hides you from bots (it does not stop bullets). In multiplayer every player sees the cloud.
- **Body armor**: a vest over the torso; torso hits deal 20% damage while it lasts (armor wears down by 25% of the raw damage it absorbs, 100 points). Toggle it in the setup menu or the lobby rules. Other limbs and the head are unprotected.
- **Maps**: Warehouse and Foundry (sunset yard with a central hall, corner bunkers, containers). Singleplayer rotates after each cleared round; pick a fixed map in the setup menu. Multiplayer: host rule "Map" (Rotate = alternates every round).

## LimbShot3D update
- **Title**: splash with "Press Any Key to Start" over silent bot fights and a flying camera. Made by X08 Games.
- **Menu**: tabs (Match, Controls & video, Debug).
- **Bot difficulty**: Easy / Normal (default) / Hard.
- **Singleplayer match**: 5 rounds, each ends at 15 kills (you, or the bot team) or 150 s; bots and you respawn after 5 s; 10 s break, 30 s game-over screen. The map changes every round when set to rotate. All adjustable.
- **Alley**: third map with two-storey buildings, balconies, side alleys and ramps. Bots use waypoints (`Level.nav_for`) to reach upper floors.
- **Bandage**: cloth only appears as it is wound on.
- Settings are now stored under the new game name, so they start at defaults once.

## Versioning
See `changelog.md`. Every change adds an entry there and bumps `config/version` in `project.godot` (shown bottom right on screen).
