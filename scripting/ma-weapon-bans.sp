// Machine Attacks weapon bans (titantf/titan#1201).
//
// Some weapons crash the server or other players when their Machine Attacks upgrades are stacked.
// The list, with the reason for each ban, is weapon-bans.json at the root of this repo;
// tools/gen_include.py writes it into ma_weapon_bans_list.inc. A banned weapon is taken away
// whenever a player gets their loadout (spawn, resupply, upgrade station) or any other weapon (a
// dropped robot weapon, a titan loadout weapon: both keep the item index of the weapon they are built
// on), and the class's stock weapon is given in its place, with a chat line that says why.
//
// titan's Machine Attacks map configs load this plugin from plugins/disabled/ and
// unload_gamemodes.cfg unloads it on every other map.
//
// It also limits how many bullets one shot fires (include/ma_bullet_limit.inc, titantf/titan#1453).
//
// !weaponbans / !bannedweapons: the list in a menu; pick one to see why it is banned.
// From the server console it prints the list.

#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <tf2>
#include <tf2_stocks>
#include <ma_weapon_bans_list>
#include <ma_bullet_limit>
#tryinclude <titan_build>

#if defined TITAN_BUILD_VERSION
	#define PLUGIN_VERSION TITAN_BUILD_VERSION
#else
	#define PLUGIN_VERSION "dev"
#endif

#define CHAT_TAG "\x07FF6B6B[Machine Attacks]\x01"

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
	HookEvent("post_inventory_application", Event_Inventory);

	// One line with names and item ids, in the console and in the SourceMod log, so a server log shows what is banned.
	char list[1024], one[96];
	for (int i = 0; i < MA_BAN_COUNT; i++)
	{
		FormatEx(one, sizeof(one), "%s%s (%d)", i > 0 ? ", " : "", g_BanName[i], g_BanId[i]);
		StrCat(list, sizeof(list), one);
	}
	PrintToServer("[ma-weapon-bans] %s loaded: %d weapons banned: %s", PLUGIN_VERSION, MA_BAN_COUNT, list);
	LogMessage("%s loaded: %d weapons banned: %s", PLUGIN_VERSION, MA_BAN_COUNT, list);

	Bullets_Init();

	// Loaded by a map config while players are already in the game.
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			OnClientPutInServer(client);
			if (IsPlayerAlive(client))
			{
				CheckClient(client);
			}
		}
	}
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
		&& FindBan(GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex")) != -1)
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

static int FindBan(int itemIndex)
{
	for (int i = 0; i < MA_BAN_COUNT; i++)
	{
		if (g_BanId[i] == itemIndex)
		{
			return i;
		}
	}
	return -1;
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
		int ban = FindBan(GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex"));
		if (ban == -1)
		{
			continue;
		}
		bool wasActive = GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon") == weapon;
		TF2_RemoveWeaponSlot(client, slot);
		int given = g_BanSlot[ban] == slot ? GiveStock(client, ban) : -1;
		if (given != -1 && wasActive)
		{
			SetEntPropEnt(client, Prop_Send, "m_hActiveWeapon", given);
		}
		LogMessage("%L had the %s (%d): taken away, stock %s", client, g_BanName[ban], g_BanId[ban], given != -1 ? "given" : "not given");
		PrintToChat(client, "%s The %s is banned here, so you have the stock weapon instead. Type !weaponbans for the list.", CHAT_TAG, g_BanName[ban]);
		PrintToChat(client, "%s Why: %s", CHAT_TAG, g_BanReason[ban]);
	}
}

static void SetPropIfAny(int entity, const char[] prop, int value)
{
	if (HasEntProp(entity, Prop_Send, prop))
	{
		SetEntProp(entity, Prop_Send, prop, value);
	}
}

static int GiveStock(int client, int ban)
{
	int weapon = CreateEntityByName(g_BanStockClass[ban]);
	if (weapon == -1)
	{
		return -1;
	}
	SetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex", g_BanStockId[ban]);
	SetPropIfAny(weapon, "m_bInitialized", 1);
	SetPropIfAny(weapon, "m_iEntityLevel", 1);
	SetPropIfAny(weapon, "m_iEntityQuality", 0);
	SetPropIfAny(weapon, "m_bValidatedAttachedEntity", 1);
	SetPropIfAny(weapon, "m_iAccountID", GetSteamAccountID(client));
	DispatchSpawn(weapon);
	EquipPlayerWeapon(client, weapon);

	if (g_BanStockClip[ban] >= 0 && HasEntProp(weapon, Prop_Data, "m_iClip1"))
	{
		SetEntProp(weapon, Prop_Data, "m_iClip1", g_BanStockClip[ban]);
	}
	if (g_BanStockAmmo[ban] >= 0 && HasEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType"))
	{
		int type = GetEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType");
		if (type > 0)
		{
			SetEntProp(client, Prop_Send, "m_iAmmo", g_BanStockAmmo[ban], _, type);
		}
	}
	return weapon;
}

public Action Command_Bans(int client, int args)
{
	if (client == 0 || !IsClientInGame(client))
	{
		ReplyToCommand(client, "Weapons banned on Machine Attacks (%s):", PLUGIN_VERSION);
		for (int i = 0; i < MA_BAN_COUNT; i++)
		{
			ReplyToCommand(client, "  %d %s (%s): %s", g_BanId[i], g_BanName[i], g_BanClass[i], g_BanReason[i]);
		}
		return Plugin_Handled;
	}
	ShowBans(client, 0);
	return Plugin_Handled;
}

static void ShowBans(int client, int first)
{
	Menu menu = new Menu(Menu_Bans);
	menu.SetTitle("Weapons banned on Machine Attacks\nPick one to see why. You get the stock weapon instead.");
	char info[8];
	char label[MA_BAN_NAME_LEN + 24];
	for (int i = 0; i < MA_BAN_COUNT; i++)
	{
		IntToString(i, info, sizeof(info));
		Format(label, sizeof(label), "%s (%s)", g_BanName[i], g_BanClass[i]);
		menu.AddItem(info, label);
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
		if (i >= 0 && i < MA_BAN_COUNT)
		{
			PrintToChat(client, "%s %s: %s", CHAT_TAG, g_BanName[i], g_BanReason[i]);
		}
		ShowBans(client, menu.Selection);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}
	return 0;
}
