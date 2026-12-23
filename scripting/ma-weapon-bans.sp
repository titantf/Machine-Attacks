// Machine Attacks weapon bans (titantf/titan#1201).
//
// Some weapons crash the server or other players when their Machine Attacks upgrades are stacked.
// The list, with the reason for each ban, is the one players vote on at titan.tf/workshop/balance
// (include/ma_ban_list.inc); without it, weapon-bans.json at the root of this repo, which
// tools/gen_include.py writes into ma_weapon_bans_list.inc. A banned weapon is taken away
// whenever a player gets their loadout (spawn, resupply, upgrade station) or any other weapon (a
// dropped robot weapon, a titan loadout weapon: both keep the item index of the weapon they are built
// on), and the class's stock weapon of that slot is given in its place, with a chat line that says why.
//
// titan's Machine Attacks map configs load this plugin from plugins/disabled/ and
// unload_gamemodes.cfg unloads it on every other map.
//
// It also limits how many bullets one shot fires (include/ma_bullet_limit.inc, titantf/titan#1453). titan-mvm
// does that on the other maps of the MvM servers and stops while this plugin runs.
//
// !weaponbans / !bannedweapons: the list in a menu; pick one to see why it is banned.
// From the server console it prints the list. ma_weapon_bans_reload (server console) reads it again.

#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <tf2>
#include <tf2_stocks>
#include <ma_ban_list>
#include <ma_stock_weapons>
#include <ma_bullet_limit>
#tryinclude <titan_build>

#if defined TITAN_BUILD_VERSION
	#define PLUGIN_VERSION TITAN_BUILD_VERSION
#else
	#define PLUGIN_VERSION "dev"
#endif

#define CHAT_TAG "\x07FF6B6B[Machine Attacks]\x01"

#define BULLETS_WAIT 1.0 // seconds after the load, in which titan-mvm takes its own limit off every player

static ConVar g_cvBulletsLimit;
static float g_fBulletsFrom;

public Plugin myinfo =
{
	name = "Machine Attacks Weapon Bans",
	author = "titan.tf",
	description = "Takes away weapons whose upgrades crash Machine Attacks servers and gives the stock weapon instead",
	version = PLUGIN_VERSION,
	url = "https://github.com/titantf/Machine-Attacks"
};

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	Bullets_AskLoad();
	return APLRes_Success;
}

public void OnPluginStart()
{
	RegConsoleCmd("sm_weaponbans", Command_Bans, "List the weapons banned on Machine Attacks and why");
	RegConsoleCmd("sm_bannedweapons", Command_Bans, "List the weapons banned on Machine Attacks and why");
	RegServerCmd("ma_weapon_bans_reload", Command_Reload, "Read the list of banned weapons again");
	HookEvent("post_inventory_application", Event_Inventory);

	LoadList();
	g_cvBulletsLimit = CreateConVar("ma_bullet_limit", "3.0",
		"Most bullets per shot on Machine Attacks, as a multiple of the gun's own. The rest becomes damage. 0 = no limit",
		_, true, 0.0, true, 100.0);
	g_fBulletsFrom = GetEngineTime() + BULLETS_WAIT;
	Bullets_Init();

	// Loaded by a map config while players are already in the game.
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			OnClientPutInServer(client);
		}
	}
	CheckEveryone();
}

/** The list, and one line with its names and item ids in the console and in the SourceMod log, so a server log shows what is banned. */
static void LoadList()
{
	if (!Bans_Load())
	{
		LogError("Cannot read %s: the built-in list is used", BANS_FILE);
	}
	char list[768], one[96];
	Ban ban;
	for (int i = 0; i < g_hBans.Length; i++)
	{
		g_hBans.GetArray(i, ban);
		FormatEx(one, sizeof(one), "%s%s (%d)", i > 0 ? ", " : "", ban.name, ban.id);
		StrCat(list, sizeof(list), one);
	}
	PrintToServer("[ma-weapon-bans] %s loaded (%s): %d weapons banned: %s", PLUGIN_VERSION, g_sBansFrom, g_hBans.Length, list);
	LogMessage("%s loaded (%s): %d weapons banned: %s", PLUGIN_VERSION, g_sBansFrom, g_hBans.Length, list);
}

/** For ma_bullet_limit.inc. */
float Bullets_Limit()
{
	return GetEngineTime() < g_fBulletsFrom ? 0.0 : g_cvBulletsLimit.FloatValue;
}

static void CheckEveryone()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client))
		{
			CheckClient(client);
		}
	}
}

public Action Command_Reload(int args)
{
	LoadList();
	CheckEveryone();
	return Plugin_Handled;
}

public void OnPluginEnd()
{
	Bullets_End();
}

public void OnClientDisconnect(int client)
{
	Bullets_Forget(client);
}

public void OnClientPutInServer(int client)
{
	Bullets_ClientIn(client);
	if (!IsFakeClient(client))
	{
		SDKHook(client, SDKHook_WeaponEquipPost, Client_WeaponEquipPost);
	}
}

/** Weapons another plugin hands out between two loadouts, such as a robot weapon picked up from the ground. */
public void Client_WeaponEquipPost(int client, int weapon)
{
	if (weapon > MaxClients && IsValidEntity(weapon) && HasEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex")
		&& Bans_Find(GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex")) != -1)
	{
		// Not now: the plugin that gives it still sets it up.
		CreateTimer(0.1, Timer_Check, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
	}
}

public void Event_Inventory(Event event, const char[] name, bool dontBroadcast)
{
	// After other plugins that hand out items on the same event.
	CreateTimer(0.1, Timer_Check, event.GetInt("userid"), TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_Check(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);
	if (client && IsClientInGame(client) && IsPlayerAlive(client))
	{
		CheckClient(client);
	}
	return Plugin_Stop;
}

static void CheckClient(int client)
{
	for (int slot = 0; slot <= 2; slot++)
	{
		int weapon = GetPlayerWeaponSlot(client, slot);
		if (weapon <= MaxClients || !IsValidEntity(weapon) || !HasEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex"))
		{
			continue;
		}
		int itemIndex = GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex");
		int row = Bans_Find(itemIndex);
		if (row == -1)
		{
			continue;
		}
		Ban ban;
		g_hBans.GetArray(row, ban);
		bool wasActive = GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon") == weapon;
		TF2_RemoveWeaponSlot(client, slot);
		int given = GiveStock(client, slot);
		if (given != -1 && wasActive)
		{
			SetEntPropEnt(client, Prop_Send, "m_hActiveWeapon", given);
		}
		LogMessage("%L had the %s (%d): taken away, stock %s", client, ban.name, itemIndex, given != -1 ? "given" : "not given");
		PrintToChat(client, "%s The %s is banned here%s. Type !weaponbans for the list.", CHAT_TAG, ban.name, given != -1 ? ", so you have the stock weapon instead" : "");
		PrintToChat(client, "%s Why: %s", CHAT_TAG, ban.reason);
	}
}

static void SetPropIfAny(int entity, const char[] prop, int value)
{
	if (HasEntProp(entity, Prop_Send, prop))
	{
		SetEntProp(entity, Prop_Send, prop, value);
	}
}

static int GiveStock(int client, int slot)
{
	int row = Stock_Find(TF2_GetPlayerClass(client), slot);
	if (row == -1)
	{
		return -1;
	}
	int weapon = CreateEntityByName(g_Stock[row].entity);
	if (weapon == -1)
	{
		return -1;
	}
	SetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex", g_Stock[row].id);
	SetPropIfAny(weapon, "m_bInitialized", 1);
	SetPropIfAny(weapon, "m_iEntityLevel", 1);
	SetPropIfAny(weapon, "m_iEntityQuality", 0);
	SetPropIfAny(weapon, "m_bValidatedAttachedEntity", 1);
	SetPropIfAny(weapon, "m_iAccountID", GetSteamAccountID(client));
	DispatchSpawn(weapon);
	EquipPlayerWeapon(client, weapon);

	if (g_Stock[row].clip >= 0 && HasEntProp(weapon, Prop_Data, "m_iClip1"))
	{
		SetEntProp(weapon, Prop_Data, "m_iClip1", g_Stock[row].clip);
	}
	if (g_Stock[row].ammo >= 0 && HasEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType"))
	{
		int type = GetEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType");
		if (type > 0)
		{
			SetEntProp(client, Prop_Send, "m_iAmmo", g_Stock[row].ammo, _, type);
		}
	}
	return weapon;
}

public Action Command_Bans(int client, int args)
{
	if (client == 0 || !IsClientInGame(client))
	{
		ReplyToCommand(client, "Weapons banned on Machine Attacks (%s, list: %s):", PLUGIN_VERSION, g_sBansFrom);
		Ban ban;
		for (int i = 0; i < g_hBans.Length; i++)
		{
			g_hBans.GetArray(i, ban);
			ReplyToCommand(client, "  %d %s: %s", ban.id, ban.name, ban.reason);
		}
		return Plugin_Handled;
	}
	ShowBans(client, 0);
	return Plugin_Handled;
}

static void ShowBans(int client, int first)
{
	if (g_hBans.Length == 0)
	{
		PrintToChat(client, "%s No weapon is banned now.", CHAT_TAG);
		return;
	}
	Menu menu = new Menu(Menu_Bans);
	menu.SetTitle("Weapons banned on Machine Attacks\nPick one to see why. You get the stock weapon instead.");
	char info[8];
	Ban ban;
	for (int i = 0; i < g_hBans.Length; i++)
	{
		g_hBans.GetArray(i, ban);
		IntToString(i, info, sizeof(info));
		menu.AddItem(info, ban.name);
	}
	menu.DisplayAt(client, first, MENU_TIME_FOREVER);
}

public int Menu_Bans(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(item, info, sizeof(info));
		int i = StringToInt(info);
		if (i >= 0 && i < g_hBans.Length) // the list may be new since the menu opened
		{
			Ban ban;
			g_hBans.GetArray(i, ban);
			PrintToChat(client, "%s %s: %s", CHAT_TAG, ban.name, ban.reason);
		}
		ShowBans(client, menu.Selection);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}
	return 0;
}
