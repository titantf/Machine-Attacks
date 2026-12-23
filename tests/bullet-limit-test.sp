// Counts the bullets of single shots on a real TF2 server, for tests/bullet-limit.sh. Never on a live server.
// One bot shoots another at arm's length. Every bullet that lands is one TraceAttack.
#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <tf2>
#include <tf2_stocks>

native bool TF2Attrib_SetByDefIndex(int entity, int index, float value);
native Address TF2Attrib_GetByDefIndex(int entity, int index);
native bool TF2Attrib_RemoveByDefIndex(int entity, int index);
native bool TF2Attrib_ClearCache(int entity);
native float TF2Attrib_GetValue(Address attribute);

#define BULLETS 45
#define DAMAGE 476

public Plugin myinfo = { name = "bullet limit test", author = "Titan", description = "", version = "1", url = "https://titan.tf" };

int g_iShooter, g_iTarget, g_iPellets, g_iShots, g_iTick, g_iSlot;
float g_fDamage, g_fYaw;
bool g_bFire;
float g_fGun, g_fBody; // bullets per shot to put on the gun and on the player, 0.0 = nothing
char g_sName[32];

public void OnPluginStart()
{
	RegServerCmd("bl_setup", Command_Setup);
	RegServerCmd("bl_attr", Command_Attr);   // gun|body|none <value>
	RegServerCmd("bl_shoot", Command_Shoot); // <name>: 3 seconds of fire
	RegServerCmd("bl_slot", Command_Slot);   // <slot>
	RegServerCmd("bl_body", Command_Body);   // <name>: the attributes on the shooter
	HookEvent("player_death", Event_Death);
}

public void Event_Death(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	LogMessage("BL death: %s, class %d", client == g_iShooter ? "shooter" : client == g_iTarget ? "target" : "other", client ? TF2_GetPlayerClass(client) : TFClass_Unknown);
}

public Action Command_Setup(int args)
{
	// Any two players on different teams get the classes and places the test needs. Again after a death.
	int found;
	g_iShooter = g_iTarget = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsClientInGame(i) || IsClientSourceTV(i) || GetClientTeam(i) < 2)
		{
			continue;
		}
		found++;
		if (!g_iShooter) { g_iShooter = i; }
		else if (!g_iTarget && GetClientTeam(i) != GetClientTeam(g_iShooter)) { g_iTarget = i; }
	}
	if (!g_iTarget)
	{
		LogMessage("BL setup: waiting, %d clients in a team, no two on different teams", found);
		g_iShooter = 0;
		return Plugin_Handled;
	}
	TF2_SetPlayerClass(g_iShooter, TFClass_Engineer);
	TF2_SetPlayerClass(g_iTarget, TFClass_Heavy);
	TF2_RespawnPlayer(g_iShooter);
	TF2_RespawnPlayer(g_iTarget);
	SetEntityMoveType(g_iShooter, MOVETYPE_NONE);
	SetEntityMoveType(g_iTarget, MOVETYPE_NONE);
	float from[3], at[3], ahead[3], angles[3];
	GetClientAbsOrigin(g_iShooter, from);
	from[2] += 10.0;
	bool open;
	for (float yaw = 0.0; yaw < 360.0 && !open; yaw += 45.0)
	{
		angles[1] = g_fYaw = yaw;
		GetAngleVectors(angles, ahead, NULL_VECTOR, NULL_VECTOR);
		for (int axis = 0; axis < 3; axis++) { at[axis] = from[axis] + ahead[axis] * 75.0; }
		TR_TraceHullFilter(from, at, view_as<float>({-26.0, -26.0, 0.0}), view_as<float>({26.0, 26.0, 84.0}), MASK_PLAYERSOLID, Trace_World);
		open = !TR_DidHit();
	}
	if (!open || !IsPlayerAlive(g_iShooter) || !IsPlayerAlive(g_iTarget) || !IsValidEntity(Gun()))
	{
		LogMessage("BL setup: waiting, room %d, alive %d %d, gun %d", open, IsPlayerAlive(g_iShooter), IsPlayerAlive(g_iTarget), Gun());
		g_iShooter = g_iTarget = 0;
		return Plugin_Handled;
	}
	Attributes();
	TeleportEntity(g_iTarget, at, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
	SDKUnhook(g_iTarget, SDKHook_TraceAttack, Target_Trace);
	SDKUnhook(g_iTarget, SDKHook_OnTakeDamagePost, Target_Damage);
	SDKHook(g_iTarget, SDKHook_TraceAttack, Target_Trace);
	SDKHook(g_iTarget, SDKHook_OnTakeDamagePost, Target_Damage);
	char class[64];
	GetEntityClassname(Gun(), class, sizeof(class));
	LogMessage("BL setup: ready, %s, yaw %.0f", class, g_fYaw);
	return Plugin_Handled;
}

public bool Trace_World(int entity, int mask)
{
	return entity == 0 || entity > MaxClients;
}

int Gun() { return GetPlayerWeaponSlot(g_iShooter, 0); }

public Action Command_Attr(int args)
{
	char where[8], value[16];
	GetCmdArg(1, where, sizeof(where));
	GetCmdArg(2, value, sizeof(value));
	g_fGun = StrEqual(where, "gun") ? StringToFloat(value) : 0.0;
	g_fBody = StrEqual(where, "body") ? StringToFloat(value) : 0.0;
	if (g_iShooter && IsValidEntity(Gun())) { Attributes(); }
	return Plugin_Handled;
}

void Attributes()
{
	TF2Attrib_RemoveByDefIndex(Gun(), BULLETS);
	TF2Attrib_RemoveByDefIndex(g_iShooter, BULLETS);
	if (g_fGun > 0.0) { TF2Attrib_SetByDefIndex(Gun(), BULLETS, g_fGun); }
	if (g_fBody > 0.0) { TF2Attrib_SetByDefIndex(g_iShooter, BULLETS, g_fBody); }
	TF2Attrib_ClearCache(g_iShooter);
	TF2Attrib_ClearCache(Gun());
}

public Action Command_Slot(int args)
{
	char slot[4];
	GetCmdArg(1, slot, sizeof(slot));
	g_iSlot = StringToInt(slot); // OnPlayerRunCmd holds it, as a bot switches guns by itself
	return Plugin_Handled;
}

public Action Command_Shoot(int args)
{
	GetCmdArg(1, g_sName, sizeof(g_sName));
	g_iPellets = g_iShots = g_iTick = 0;
	g_fDamage = 0.0;
	g_bFire = true;
	CreateTimer(3.0, Timer_Done);
	return Plugin_Handled;
}

public Action Timer_Done(Handle timer)
{
	g_bFire = false;
	if (!g_iShots)
	{
		char held[64] = "nothing";
		int weapon = GetEntPropEnt(g_iShooter, Prop_Send, "m_hActiveWeapon");
		if (weapon > 0) { GetEntityClassname(weapon, held, sizeof(held)); }
		LogMessage("BL no hit: alive %d %d, class %d, holds %s", IsPlayerAlive(g_iShooter), IsPlayerAlive(g_iTarget), TF2_GetPlayerClass(g_iShooter), held);
	}
	LogMessage("BL shot %s: %d shots, %.1f bullets a shot, %.0f damage a shot", g_sName, g_iShots,
		g_iShots ? float(g_iPellets) / float(g_iShots) : 0.0, g_iShots ? g_fDamage / float(g_iShots) : 0.0);
	return Plugin_Stop;
}

public Action Command_Body(int args)
{
	char name[32];
	GetCmdArg(1, name, sizeof(name));
	Address bullets = TF2Attrib_GetByDefIndex(g_iShooter, BULLETS), damage = TF2Attrib_GetByDefIndex(g_iShooter, DAMAGE);
	LogMessage("BL body %s: bullets %.3f damage %.3f", name, bullets == Address_Null ? 1.0 : TF2Attrib_GetValue(bullets),
		damage == Address_Null ? 1.0 : TF2Attrib_GetValue(damage));
	return Plugin_Handled;
}

public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon)
{
	if (client != g_iShooter && client != g_iTarget || !IsPlayerAlive(client))
	{
		return Plugin_Continue;
	}
	vel[0] = vel[1] = vel[2] = 0.0;
	buttons = 0;
	if (client == g_iTarget)
	{
		SetEntityHealth(client, 30000);
		return Plugin_Changed;
	}
	angles[0] = angles[2] = 0.0;
	angles[1] = g_fYaw;
	TeleportEntity(client, NULL_VECTOR, angles, NULL_VECTOR);
	int want = GetPlayerWeaponSlot(client, g_iSlot);
	if (want > 0 && GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon") != want)
	{
		weapon = want;
	}
	if (g_bFire)
	{
		buttons = IN_ATTACK;
		if (g_iSlot < 2 && want > 0 && GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon") == want)
		{
			SetEntProp(want, Prop_Send, "m_iClip1", 6);
		}
	}
	return Plugin_Changed;
}

public Action Target_Trace(int victim, int &attacker, int &inflictor, float &damage, int &damagetype, int &ammotype, int hitbox, int hitgroup)
{
	if (attacker == g_iShooter && g_bFire)
	{
		g_iPellets++;
		if (GetGameTickCount() != g_iTick)
		{
			g_iTick = GetGameTickCount();
			g_iShots++;
		}
	}
	return Plugin_Continue;
}

public void Target_Damage(int victim, int attacker, int inflictor, float damage, int damagetype)
{
	if (attacker == g_iShooter && g_bFire)
	{
		g_fDamage += damage;
	}
}
