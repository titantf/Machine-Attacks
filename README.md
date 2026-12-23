# Machine Attacks

Plugins and settings of titan.tf's Machine Attacks servers (Mann vs. Machine with Machine Attacks
upgrades). First in here: the weapon ban list ([titantf/titan#1201](https://github.com/titantf/titan/issues/1201)).

## Banned weapons

Some weapons crash the server or other players when their upgrades are stacked. On Machine Attacks maps
they are taken away when a player gets their loadout or picks up a dropped robot weapon built on one, and the class's stock weapon is given instead, with
a chat line that says why. In game, `!weaponbans` shows the list; titan.tf shows it on the
[rules page](https://titan.tf/rules#machine-attacks-weapons).

| Weapon | Class | Why |
|---|---|---|
| Hitman's Heatmaker (752) | Sniper | With max firing speed and extra bullets per shot, its Focus fires so many shots that everyone else on the server crashes ([Issue-Tracking#85](https://github.com/titantf/Issue-Tracking/issues/85)). |
| Cow Mangler 5000 (441) | Soldier | Players used its upgrades to crash other players' games on purpose ([Issue-Tracking#41](https://github.com/titantf/Issue-Tracking/issues/41)). |
| Machina (526) | Sniper | Banned on the old Machine Attacks servers together with the Heatmaker. No crash report is on file, so it stays banned until it is tested. |
| Shooting Star (30665) | Sniper | It is a reskin of the Machina and can crash the server the same way on Machine Attacks maps ([titan#1674](https://github.com/titantf/titan/issues/1674)). |

That is the list built into the plugin, and the one titan.tf started with. The first three are every ban the Machine Attacks servers had (the old `blockweapons_ma` plugin, 2023), and this
plugin replaces it. The number is the TF2 item index: look it up in the server's
`tf/scripts/items/items_game.txt`, and add every reskin of the weapon too, each has its own index.

### Change the list

Suggest a ban, or the end of one, in the [weapon balance votes](https://titan.tf/workshop/balance?list=ma-bans) on
titan.tf (titantf/titan#1706). When it passes and staff accept it, titan's plugin `titan-ma-balance` fetches the new
list at the next map start, writes it to `data/ma_weapon_bans.txt` (format: `scripting/include/ma_ban_list.inc`) and
runs `ma_weapon_bans_reload`. That file wins over the list in this repo.

The list in this repo is for servers without that file:

1. Edit [`weapon-bans.json`](weapon-bans.json): item index, name, class, the reason players read and a link
   to the report. The stock weapon of the player's class and slot comes from `scripting/include/ma_stock_weapons.inc`.
2. Run `python3 tools/gen_include.py` and commit both files. CI fails when the include does not match the JSON.
3. Push to `main`. The release goes up within minutes and titan's game servers install it at their next map
   change (below).

## Bullet limit

Stacked "bullets per shot" makes a gun fire 5 to 20 times its bullets, several times a second, and every player's
game has to draw each one. That is a suspect for the crashes of whole groups of players
([titan#1453](https://github.com/titantf/titan/issues/1453)). On Machine Attacks maps a gun fires at most 3 times its
normal bullets (`ma_bullet_limit`, 0 = no limit), and the rest goes into its damage, for players and robots alike.
Upgrades stay as bought. The code is `scripting/include/ma_bullet_limit.inc`; it needs `tf2attributes`, and without it
the limit is off and the SourceMod error log says so.

titan's plugin `titan-mvm` has the same limit, a fixed 3, for the other maps of the MvM servers. Its
`titan-mvm/bullet-limit.sp` is a copy of `ma_bullet_limit.inc`: change both together. While `ma-weapon-bans` runs
`titan-mvm` takes its own limit off, so a gun is never limited twice. `tests/bullet-limit.sh` shows all of this on a
real TF2 server.

## Plugin

`scripting/ma-weapon-bans.sp`, SourceMod 1.12, no extensions besides the stock TF2, SDKTools and SDKHooks ones. The bullet limit
uses the `tf2attributes` plugin when it is there.

- Loaded by titan's Machine Attacks map configs from `plugins/disabled/`, unloaded on every other map
  (`game/custom/mvm/map-cfg` in titantf/titan).
- `sm_weaponbans`, `sm_bannedweapons`: the list as a menu, pick one for the reason. From the server console
  it prints the list.
- `ma_weapon_bans_reload` (server console): reads the list again and checks every player.
- On load it prints `[ma-weapon-bans] <version> loaded (<built in or titan.tf version n>): <n> weapons banned: <name> (<item index>), ...` (also in the SourceMod log). Every weapon it
  takes away is logged to the SourceMod log.

## Releases and updates

Each push to `main` builds with the shared titan workflow (`titantf/.github` `sourcemod-plugin.yml`): a release
`v1.0.<run>` with the `.smx`, a zip, `weapon-bans.json` and a signed `manifest.json`, and the `plugins-stable`
channel moves to it. titan's servers follow that channel with `plugin-pull` (`Machine-Attacks stable` in their
sources file) and swap the plugin in at the next map change, after a warning in chat. See
[PLUGIN-UPDATES.md](https://github.com/titantf/titan/blob/main/game/server/PLUGIN-UPDATES.md).

Rollback: set the repository variable `PLUGINS_STABLE_HOLD=true`, then run the Build workflow by hand with
`promote: <older tag>`.

## License

GPL-3.0, like SourceMod.
