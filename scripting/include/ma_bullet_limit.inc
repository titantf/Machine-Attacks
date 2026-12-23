// The bullet limit (titantf/titan#1453).
//
// With stacked "bullets per shot" a gun fires 5 to 20 times its bullets, several times a second. Every
// player's own game draws each of those bullets, so one gun can overload the games of everybody near it.
// Here a gun fires at most ma_bullet_limit times its normal bullets, and what is taken off goes into its
// damage: 20 times the bullets become 3 times the bullets with 6.67 times the damage each. Players and robots.
//
// It is done with two attributes on the player who holds the gun, which TF2 multiplies with the gun's own.
// The gun keeps its upgrades as bought, so the upgrade station, refunds and auto-upgrade see nothing new. TF2
// sends both to every player, whose game works out the number of bullets from them.
//
// Needs tf2attributes. Without it the limit is off, and the load line says so.
#if defined _ma_bullet_limit_included
 #endinput
#endif
#define _ma_bullet_limit_included

native bool TF2Attrib_SetByDefIndex(int entity, int index, float value);
native Address TF2Attrib_GetByDefIndex(int entity, int index);
native bool TF2Attrib_RemoveByDefIndex(int entity, int index);
native bool TF2Attrib_ClearCache(int entity);
native float TF2Attrib_GetValue(Address attribute);

#define BULLETS_EVERY 0.25 // seconds between two looks: an upgrade bought with the gun in hand

#define BULLETS_SLOTS 6 // weapon slots of a TF2 player

enum
{
	Bullets_Count,  // "bullets per shot bonus"
	Bullets_Damage, // "damage bonus HIDDEN"
	Bullets_Attributes
};
static const int s_BulletsIndex[Bullets_Attributes] = {45, 476};

static ConVar g_cvBulletsLimit;
static float g_fBulletsSet[MAXPLAYERS + 1][Bullets_Attributes];  // what is on the player from here, 0.0 = nothing
static float g_fBulletsBase[MAXPLAYERS + 1][Bullets_Attributes]; // what was there before (a robot's own)
static bool g_bBulletsTold[MAXPLAYERS + 1];
static StringMap g_hBulletsLogged;

/** Guns that fire bullets. Bullets per shot does nothing for the rest, so their damage must not change. */
static const char s_BulletsGuns[][] =
{
	"tf_weapon_scattergun", "tf_weapon_soda_popper", "tf_weapon_pep_brawler_blaster", "tf_weapon_handgun_scout",
	"tf_weapon_shotgun", "tf_weapon_sentry_revenge", "tf_weapon_minigun", "tf_weapon_pistol", "tf_weapon_smg",
	"tf_weapon_charged_smg", "tf_weapon_revolver", "tf_weapon_sniperrifle"
};

void Bullets_AskLoad()
{
	MarkNativeAsOptional("TF2Attrib_SetByDefIndex");
	MarkNativeAsOptional("TF2Attrib_GetByDefIndex");
	MarkNativeAsOptional("TF2Attrib_RemoveByDefIndex");
	MarkNativeAsOptional("TF2Attrib_ClearCache");
	MarkNativeAsOptional("TF2Attrib_GetValue");
}

static bool Bullets_Ready()
{
	return GetFeatureStatus(FeatureType_Native, "TF2Attrib_SetByDefIndex") == FeatureStatus_Available
		&& GetFeatureStatus(FeatureType_Native, "TF2Attrib_ClearCache") == FeatureStatus_Available;
}

void Bullets_Init()
{
	g_cvBulletsLimit = CreateConVar("ma_bullet_limit", "3.0",
		"Most bullets per shot on Machine Attacks, as a multiple of the gun's own. The rest becomes damage. 0 = no limit",
		_, true, 0.0, true, 100.0);
	g_hBulletsLogged = new StringMap();
	HookEvent("player_death", Event_BulletsDeath);
	CreateTimer(BULLETS_EVERY, Timer_Bullets, _, TIMER_REPEAT);
	if (Bullets_Ready())
	{
		PrintToServer("[ma-weapon-bans] bullet limit on: at most %.1fx bullets per shot, the rest becomes damage", g_cvBulletsLimit.FloatValue);
		LogMessage("bullet limit on: at most %.1fx bullets per shot, the rest becomes damage", g_cvBulletsLimit.FloatValue);
	}
	else
	{
		LogError("bullet limit OFF: tf2attributes is not running");
	}
}

void Bullets_ClientIn(int client)
{
	Bullets_Forget(client);
	g_bBulletsTold[client] = false;
	SDKHook(client, SDKHook_WeaponSwitchPost, Client_BulletsSwitchPost);
}

void Bullets_Forget(int client)
{
	for (int which = 0; which < Bullets_Attributes; which++)
	{
		g_fBulletsSet[client][which] = 0.0;
	}
}

void Bullets_End()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			Bullets_Restore(client);
		}
	}
}

public void Client_BulletsSwitchPost(int client, int weapon)
{
	Bullets_Check(client);
}

public Action Timer_Bullets(Handle timer)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			Bullets_Check(client);
		}
	}
	return Plugin_Continue;
}

/** A robot's next life starts from its own attributes. */
public void Event_BulletsDeath(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client && IsClientInGame(client))
	{
		Bullets_Restore(client);
	}
}

static float Bullets_Value(int entity, int index)
{
	Address attribute = TF2Attrib_GetByDefIndex(entity, index);
	return attribute == Address_Null ? 1.0 : TF2Attrib_GetValue(attribute);
}

static bool Bullets_Same(float a, float b)
{
	return FloatAbs(a - b) < 0.001;
}

/** The player's own value: what is there now, unless that came from here. */
static float Bullets_Base(int client, int which)
{
	float now = Bullets_Value(client, s_BulletsIndex[which]);
	float ours = g_fBulletsSet[client][which];
	return ours != 0.0 && Bullets_Same(now, ours) ? g_fBulletsBase[client][which] : now;
}

static bool Bullets_IsGun(const char[] classname)
{
	if (StrEqual(classname, "tf_weapon_shotgun_building_rescue")) // the Rescue Ranger fires a bolt
	{
		return false;
	}
	for (int i = 0; i < sizeof(s_BulletsGuns); i++)
	{
		if (StrContains(classname, s_BulletsGuns[i]) == 0)
		{
			return true;
		}
	}
	return false;
}

static void Bullets_Check(int client)
{
	if (!Bullets_Ready() || !IsPlayerAlive(client))
	{
		return;
	}
	float limit = g_cvBulletsLimit.FloatValue;
	int weapon = GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon");
	char classname[64];
	if (limit <= 0.0 || weapon <= MaxClients || !IsValidEntity(weapon) || !GetEntityClassname(weapon, classname, sizeof(classname))
		|| !Bullets_IsGun(classname))
	{
		Bullets_Restore(client);
		return;
	}
	float total = Bullets_Value(weapon, s_BulletsIndex[Bullets_Count]) * Bullets_Base(client, Bullets_Count);
	if (total <= limit + 0.01)
	{
		Bullets_Restore(client);
		return;
	}
	bool changed = Bullets_Put(client, Bullets_Count, limit / total);
	changed = Bullets_Put(client, Bullets_Damage, total / limit) || changed;
	if (changed)
	{
		Bullets_ClearCache(client);
		Bullets_Tell(client, classname, total, limit);
	}
}

static bool Bullets_Put(int client, int which, float factor)
{
	float base = Bullets_Base(client, which);
	float value = base * factor;
	if (g_fBulletsSet[client][which] != 0.0 && Bullets_Same(Bullets_Value(client, s_BulletsIndex[which]), value))
	{
		return false;
	}
	TF2Attrib_SetByDefIndex(client, s_BulletsIndex[which], value);
	g_fBulletsBase[client][which] = base;
	g_fBulletsSet[client][which] = value;
	return true;
}

static void Bullets_Restore(int client)
{
	bool changed = false;
	for (int which = 0; which < Bullets_Attributes; which++)
	{
		float ours = g_fBulletsSet[client][which];
		if (ours == 0.0)
		{
			continue;
		}
		g_fBulletsSet[client][which] = 0.0;
		if (!Bullets_Ready() || !Bullets_Same(Bullets_Value(client, s_BulletsIndex[which]), ours))
		{
			continue; // somebody else changed it since
		}
		if (Bullets_Same(g_fBulletsBase[client][which], 1.0))
		{
			TF2Attrib_RemoveByDefIndex(client, s_BulletsIndex[which]);
		}
		else
		{
			TF2Attrib_SetByDefIndex(client, s_BulletsIndex[which], g_fBulletsBase[client][which]);
		}
		changed = true;
	}
	if (changed)
	{
		Bullets_ClearCache(client);
	}
}

/** TF2 also remembers in each gun what the gun and its owner make together, so every gun has to work it out again. */
static void Bullets_ClearCache(int client)
{
	TF2Attrib_ClearCache(client);
	for (int slot = 0; slot < BULLETS_SLOTS; slot++)
	{
		int weapon = GetPlayerWeaponSlot(client, slot);
		if (weapon > MaxClients && IsValidEntity(weapon))
		{
			TF2Attrib_ClearCache(weapon);
		}
	}
}

/** One log line for each robot or player class with a gun and its number of bullets, one chat line for each player. */
static void Bullets_Tell(int client, const char[] classname, float total, float limit)
{
	char who[64], key[160];
	if (IsFakeClient(client))
	{
		GetClientName(client, who, sizeof(who));
	}
	else
	{
		FormatEx(who, sizeof(who), "a player (class %d)", view_as<int>(TF2_GetPlayerClass(client)));
	}
	FormatEx(key, sizeof(key), "%s|%s|%.1f", who, classname, total);
	if (g_hBulletsLogged.SetValue(key, 1, false))
	{
		LogMessage("bullet limit: %s, %s: %.2fx bullets to %.2fx, damage x%.2f", who, classname, total, limit, total / limit);
	}
	if (!g_bBulletsTold[client] && !IsFakeClient(client))
	{
		g_bBulletsTold[client] = true;
		PrintToChat(client, "\x07FF6B6B[Machine Attacks]\x01 Your gun fires %.1fx bullets instead of %.1fx here, and each one hits x%.1f harder: same damage, and other players' games keep up.",
			limit, total, total / limit);
	}
}
