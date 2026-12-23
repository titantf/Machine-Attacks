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

int g_iShooter, g_iTarget, g_iPellets, g_iShots, g_iTick;
float g_fDamage;
bool g_bFire;
char g_sName[32];

public void OnPluginStart()
{
	RegServerCmd("bl_setup", Command_Setup);
	RegServerCmd("bl_attr", Command_Attr);   // gun|body|none <value>
	RegServerCmd("bl_shoot", Command_Shoot); // <name>: 3 seconds of fire
	RegServerCmd("bl_slot", Command_Slot);   // <slot>
	RegServerCmd("bl_body", Command_Body);   // <name>: the attributes on the shooter
}

public Action Command_Setup(int args)
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsClientInGame(i) || IsClientSourceTV(i) || GetClientTeam(i) < 2)
		{
			continue;
		}
		if (!g_iShooter && TF2_GetPlayerClass(i) == TFClass_Engineer) { g_iShooter = i; }
		else if (!g_iTarget && TF2_GetPlayerClass(i) == TFClass_Heavy) { g_iTarget = i; }
	}
	if (!g_iShooter || !g_iTarget)
	{
		LogMessage("BL setup: no bots");
		g_iShooter = g_iTarget = 0;
		return Plugin_Handled;
	}
	TF2_RespawnPlayer(g_iShooter);
	TF2_RespawnPlayer(g_iTarget);
	SDKHook(g_iTarget, SDKHook_TraceAttack, Target_Trace);
	SDKHook(g_iTarget, SDKHook_OnTakeDamagePost, Target_Damage);
	SetEntityMoveType(g_iShooter, MOVETYPE_NONE);
	SetEntityMoveType(g_iTarget, MOVETYPE_NONE);
	float at[3];
	GetClientAbsOrigin(g_iShooter, at);
	at[0] += 55.0;
	TeleportEntity(g_iTarget, at, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
	LogMessage("BL setup: ready, teams %d %d", GetClientTeam(g_iShooter), GetClientTeam(g_iTarget));
	return Plugin_Handled;
}

int Gun() { return GetPlayerWeaponSlot(g_iShooter, 0); }

public Action Command_Attr(int args)
{
	char where[8], value[16];
	GetCmdArg(1, where, sizeof(where));
	GetCmdArg(2, value, sizeof(value));
	TF2Attrib_RemoveByDefIndex(Gun(), BULLETS);
	TF2Attrib_RemoveByDefIndex(g_iShooter, BULLETS);
	if (StrEqual(where, "gun")) { TF2Attrib_SetByDefIndex(Gun(), BULLETS, StringToFloat(value)); }
	if (StrEqual(where, "body")) { TF2Attrib_SetByDefIndex(g_iShooter, BULLETS, StringToFloat(value)); }
	TF2Attrib_ClearCache(g_iShooter);
	TF2Attrib_ClearCache(Gun());
	return Plugin_Handled;
}

public Action Command_Slot(int args)
{
	char slot[4], class[64];
	GetCmdArg(1, slot, sizeof(slot));
	int weapon = GetPlayerWeaponSlot(g_iShooter, StringToInt(slot));
	GetEntityClassname(weapon, class, sizeof(class));
	FakeClientCommand(g_iShooter, "use %s", class);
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
	angles[0] = angles[1] = angles[2] = 0.0;
	TeleportEntity(client, NULL_VECTOR, angles, NULL_VECTOR);
	if (g_bFire)
	{
		buttons = IN_ATTACK;
		if (GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon") == Gun())
		{
			SetEntProp(Gun(), Prop_Send, "m_iClip1", 6);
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
