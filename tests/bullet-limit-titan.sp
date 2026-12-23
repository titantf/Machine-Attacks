// titan-mvm's bullet limit without the rest of titan-mvm, for tests/bullet-limit.sh. Never on a live server.
// bullets.sp and bullet-limit.sp are titan's own files (game/tf/addons/sourcemod/scripting/titan-mvm).
#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <tf2>
#include <tf2_stocks>
#include "bullets.sp"
#include "bullet-limit.sp"

public Plugin myinfo = { name = "bullet limit of titan-mvm", author = "Titan", description = "", version = "1", url = "https://titan.tf" };

public void OnPluginStart()
{
	Bullets_Init();
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client)) { Bullets_ClientIn(client); }
	}
}

public void OnClientPutInServer(int client) { Bullets_ClientIn(client); }
public void OnClientDisconnect(int client) { Bullets_Forget(client); }
public void OnPluginEnd() { Bullets_End(); }

/** The test map is not an MvM map. */
bool Mvm_IsMvM() { return true; }

void Titan_PrintToChat(int client, const char[] format, any ...)
{
	char line[254];
	VFormat(line, sizeof(line), format, 3);
	PrintToChat(client, "%s", line);
}
