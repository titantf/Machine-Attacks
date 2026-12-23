#!/bin/bash
# Shows on a real TF2 server that a gun with stacked "bullets per shot" fires at most 3 times its bullets, with the same
# damage (scripting/include/ma_bullet_limit.inc, titantf/titan#1453), and that ma-weapon-bans and titan-mvm, which both
# have the limit, never limit a gun twice. .github/workflows/bullet-limit.yml runs it as root
# on a throwaway GitHub-hosted runner, never on a live server.
#
#   bullet-limit.sh <checkout of titantf/titan> <out dir>
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && $(id -u) == 0 && ! -e /srv/tf2 ]] || { echo "only as root on a fresh GitHub-hosted runner"; exit 2; }
TITAN=$(cd "$1" && pwd) OUT=$2
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FIFO=/run/bullet-console LOG=/var/log/srcds.log
say() { echo; echo "=== $*"; }
die() { echo "FAILED: $*"; smlog 2>/dev/null | grep -v ' stuck (' | tail -n 60; grep -av ' stuck (' "$LOG" 2>/dev/null | tail -n 80 || true; exit 1; }
. "$TITAN/game/tests/tf2-server.sh"
mkdir -p "$OUT"

say "compile" # first, as TF2 takes minutes to download
export VENDOR_CACHE=/var/cache/titan-vendor
mkdir -p /tmp/sm /tmp/smx
bash "$TITAN/game/scripts/vendor.sh" fetch sourcemod /tmp/sm
SCR=$TITAN/game/tf/addons/sourcemod/scripting
build() { # source, more include dirs
	(cd "$(dirname "$1")" && /tmp/sm/addons/sourcemod/scripting/spcomp64 "$(basename "$1")" -i/tmp/sm/addons/sourcemod/scripting/include \
		-i"$ROOT/scripting/include" -i"$SCR/include" ${2:+-i"$2"} -o"/tmp/smx/$(basename "${1%.sp}").smx") || die "$1 does not compile"
}
build "$ROOT/scripting/ma-weapon-bans.sp"
build "$ROOT/tests/bullet-limit-test.sp"
# titan-mvm's side: titan's own files, or the ones it is about to get.
MVM=/tmp/titan-mvm; mkdir -p $MVM
if [[ -e $SCR/titan-mvm/bullets.sp ]]; then
	cp "$SCR"/titan-mvm/{bullets,bullet-limit}.sp $MVM/
	cmp $MVM/bullet-limit.sp "$ROOT/scripting/include/ma_bullet_limit.inc" || die "titan-mvm/bullet-limit.sp in titan is not the same as ma_bullet_limit.inc here"
	echo "titan-mvm's files are from titan"
else
	cp "$ROOT/tests/titan-mvm/bullets.sp" $MVM/; cp "$ROOT/scripting/include/ma_bullet_limit.inc" $MVM/bullet-limit.sp
	echo "titan-mvm's files are from tests/titan-mvm"
fi
build "$ROOT/tests/bullet-limit-titan.sp" $MVM
build "$TITAN/game/server/plugins/tf2attributes.sp"

tf2_server
SM=$TF/addons/sourcemod
for a in metamod sourcemod; do bash "$TITAN/game/scripts/vendor.sh" fetch $a $TF; done
rm -f $SM/plugins/{nextmap,randomcycle,rockthevote,nominations,mapchooser}.smx
# The same gamedata as titan's game/server/setup.sh.
curl -fsSL --retry 3 -o $SM/gamedata/tf2.attributes.txt https://github.com/FlaminSarge/tf2attributes/releases/download/v1.7.5.1/tf2.attributes.txt
echo "be6c3c62b2bda83da2c33ecde00a111572591d3386fe51e59c7f2283078dda22  $SM/gamedata/tf2.attributes.txt" | sha256sum -c -
cp /tmp/smx/{tf2attributes,bullet-limit-test}.smx $SM/plugins/
mkdir -p $SM/plugins/disabled $SM/logs; cp /tmp/smx/{ma-weapon-bans,bullet-limit-titan}.smx $SM/plugins/disabled/
chown -R tf2:tf2 $TF/addons

say "a server with two bots"
printf 'hostname "bullets"\nsv_lan 1\nmp_timelimit 0\nsv_hibernate_when_empty 0\ntf_allow_server_hibernation 0\ntf_bot_quota 0\ntf_bot_reevaluate_class_in_spawnroom 0\ntf_bot_keep_class_after_death 1\nmp_friendlyfire 1\nmp_disable_respawn_times 1\ntf_use_fixed_weaponspreads 1\ntf_weapon_criticals 0\ntf_damage_disablespread 1\nsv_cheats 1\nlog on\nsv_logecho 1\n' >$TF/cfg/server.cfg
chown tf2:tf2 $TF/cfg/server.cfg
mkfifo $FIFO; : >$LOG; exec 9<>$FIFO
send() { echo "$1" >&9; }
smlog() { cat $SM/logs/L*.log $SM/logs/errors_*.log 2>/dev/null | tr -d '\r' || true; }
wait_for() { # seconds, regex in the plugin log
	local end=$((SECONDS + $1))
	while ((SECONDS < end)); do
		smlog | grep -qE "$2" && return 0
		pgrep -x srcds_linux >/dev/null || die "the server stopped"
		sleep 1
	done
	return 1
}
nth() { # seconds, count, plugin, text: the line is in the plugin log that many times
	local end=$((SECONDS + $1))
	while (($(smlog | grep -cF "[disabled/$3.smx] $4") < $2)); do
		((SECONDS < end)) || die "$3 did not say '$4' $2 times"
		sleep 1
	done
}
cd $SRV
setsid script -qfc "setpriv --reuid=tf2 --regid=tf2 --init-groups env HOME=$T LD_LIBRARY_PATH=.:bin ./srcds_linux -game tf -console -norestart -insecure -nohltv -port 27015 +ip 0.0.0.0 +sv_lan 1 +maxplayers 24 +map ctf_2fort" /dev/null <$FIFO >>$LOG 2>&1 &
for _ in $(seq 120); do grep -aq 'Log file started\|started map' $LOG && break; sleep 2; done
sleep 15
# TF2's puppet bots: they only do what the test plugin tells them. The bots of tf_bot_add change class and kill themselves.
send 'bot -team red -class engineer -name Shooter'; send 'bot -team blue -class heavyweapons -name Target'
sleep 8
send status
send 'mp_waitingforplayers_cancel 1'; sleep 8 # the round starts again
for _ in $(seq 6); do send bl_setup; wait_for 5 'BL setup: ready' && break; done
wait_for 1 'BL setup: ready' || die "no bots to test with"
smlog | grep -oE 'BL setup: .*'
send 'bl_slot 0'; sleep 2

shot() { # name
	local try line
	for try in 1 2 3; do
		send "bl_shoot $1.$try"
		wait_for 10 "BL shot $1\\.$try:" || die "$1: no result"
		line=$(smlog | grep -oE "BL shot $1\\.$try: .*" | head -n 1)
		[[ $line == *": 0 shots"* ]] || break
		echo "$line, once more"; send bl_setup; sleep 3
	done
	echo "${line/$1.$try:/$1:}" | tee -a "$OUT/shots.txt"
	[[ $line != *": 0 shots"* ]] || die "$1: the shooter hits nothing"
}
body() { send "bl_body $1"; wait_for 5 "BL body $1:" || die "$1: no attributes"; smlog | grep -oE "BL body $1: .*" | tee -a "$OUT/body.txt"; }
of() { sed -nE "s/^BL shot $1: ([0-9]+) shots, ([0-9.]+) bullets a shot, ([0-9]+) damage a shot/\\$2/p" "$OUT/shots.txt"; }
is() { awk -v a="$1" -v b="$2" -v t="$3" 'BEGIN { exit !(a >= b * (1 - t) && a <= b * (1 + t)) }'; }

say "without the plugin"
shot normal
send 'bl_slot 1'; sleep 2; shot pistol
send 'bl_slot 0'; send 'bl_attr gun 20'; sleep 2; shot open
say "with the plugin"
send 'sm plugins load disabled/ma-weapon-bans'
nth 10 1 ma-weapon-bans 'bullet limit on: at most 3.0x'
sleep 1; body gun; shot gun
send 'bl_slot 1'; sleep 2; body second; shot second # another gun right after the limited one
send 'bl_slot 0'; sleep 2
send 'bl_slot 2'; sleep 2; body wrench
send 'bl_slot 0'; sleep 2; body again; shot again
send 'bl_attr body 20'; sleep 1; body robot; shot robot
send 'bl_attr none'; sleep 1; body none; shot none
send 'bl_attr gun 2'; sleep 1; body small; shot small
send 'bl_attr gun 5.5'; sleep 1; body scout; shot scout
say "after the plugin is unloaded"
send 'sm plugins unload disabled/ma-weapon-bans'; sleep 2; body unloaded; shot unloaded
say "titan-mvm's limit, on the maps without ma-weapon-bans"
send 'bl_attr gun 20'; sleep 1
send 'sm plugins load disabled/bullet-limit-titan'
nth 10 1 bullet-limit-titan 'bullet limit on: at most 3.0x'
sleep 1; body mvm; shot mvm
send 'bl_attr body 20'; sleep 1; body mvmrobot; shot mvmrobot
send 'bl_attr gun 20'; sleep 1
say "both at once, as on a Machine Attacks map"
send 'sm plugins load disabled/ma-weapon-bans'
nth 10 1 bullet-limit-titan 'bullet limit off here'
nth 10 2 ma-weapon-bans 'bullet limit on: at most 3.0x'
sleep 1; body both; shot both
send 'bl_attr body 20'; sleep 1; body bothrobot; shot bothrobot
send 'bl_attr gun 20'; send 'bl_slot 1'; sleep 2; body bothsecond; shot bothsecond
send 'bl_slot 0'; sleep 2; body bothagain; shot bothagain
say "ma-weapon-bans goes, as on the next map"
send 'sm plugins unload disabled/ma-weapon-bans'
nth 10 2 bullet-limit-titan 'bullet limit on: at most 3.0x'
sleep 1; body back; shot back
send 'sm plugins unload disabled/bullet-limit-titan'; sleep 2; body end; shot end
smlog | grep -oE 'bullet limit: .*' | tee "$OUT/limit-lines.txt"
cat $SM/logs/errors_*.log 2>/dev/null | cut -c1-200 | head -n 20 || true

N=$(of normal 2) FULL=$(of open 3)
((${N%.*} >= 9 && ${N%.*} <= 10)) || die "a normal shot lands $N bullets, not 10: the test does not count right"
is "$(of open 2)" 200 0.1 || die "20x lands $(of open 2) bullets without the plugin: the fault does not show"
for c in gun again robot mvm mvmrobot both bothrobot bothagain back; do
	is "$(of $c 2)" 30 0.05 || die "$c: $(of $c 2) bullets a shot, not 30"
	is "$(of $c 3)" "$FULL" 0.05 || die "$c: $(of $c 3) damage a shot, $FULL without the limit"
done
is "$(of scout 2)" 30 0.05 || die "scout: $(of scout 2) bullets"
is "$(of none 2)" 10 0.05 && is "$(of none 3)" "$(of normal 3)" 0.05 || die "a normal gun changed"
is "$(of second 2)" 1 0.05 && is "$(of second 3)" "$(of pistol 3)" 0.05 || die "the pistol changed: $(of pistol 2) and $(of pistol 3), then $(of second 2) and $(of second 3)"
is "$(of bothsecond 2)" 1 0.05 && is "$(of bothsecond 3)" "$(of pistol 3)" 0.05 || die "the pistol changed with both plugins: $(of bothsecond 2) and $(of bothsecond 3)"
is "$(of end 2)" 200 0.1 && is "$(of end 3)" "$FULL" 0.05 || die "titan-mvm's limit stays after unload"
is "$(of small 2)" 20 0.05 || die "2x bullets changed"
is "$(of unloaded 2)" 55 0.1 || die "the limit stays after unload"
for c in second wrench none small unloaded bothsecond end; do grep -q "BL body $c: bullets 1.000 damage 1.000" "$OUT/body.txt" || die "$c: something is left on the player"; done
# 20x limited once: 3/20 of the bullets, 20/3 of the damage. Twice would be other numbers.
for c in gun mvm both bothagain back; do grep -q "BL body $c: bullets 0.150 damage 6.667" "$OUT/body.txt" || die "$c: not limited exactly once"; done

say "PASSED"
{
	echo "**A gun fires at most 3x its bullets, with the same damage** (TF2 $(sed -n 's/^PatchVersion=//p' $TF/steam.inf | tr -d '\r'))"
	echo; echo "| Shotgun | Bullets a shot | Damage a shot |"; echo "|---|---|---|"
	for c in normal open gun robot scout small pistol second unloaded mvm mvmrobot both bothrobot bothsecond back end; do echo "| $c | $(of $c 2) | $(of $c 3) |"; done
} >>"$GITHUB_STEP_SUMMARY"
send quit
