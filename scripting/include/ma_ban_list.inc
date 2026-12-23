// The ban list in use (titantf/titan#1706): the one titan.tf's players voted for, else the built-in one.
//
// titan's plugin titan-ma-balance asks titan.tf for the list a few seconds into a map, writes it to
// data/ma_weapon_bans.txt and runs ma_weapon_bans_reload:
//
//   "weapon_bans"
//   {
//       "version"  "3"
//       "1"  { "name" "Huntsman"  "ids" "56 1005"  "reason" "Why, as players read it." }
//   }
//
// Without that file, or when it cannot be read, the list is ma_weapon_bans_list.inc.
#if defined _ma_ban_list_included
 #endinput
#endif
#define _ma_ban_list_included

#include <ma_weapon_bans_list>

#define BANS_FILE "data/ma_weapon_bans.txt"
#define BANS_IDS_LEN 256

enum struct Ban
{
	int id; // the first item index, for the log
	char name[MA_BAN_NAME_LEN];
	char reason[MA_BAN_REASON_LEN];
}

ArrayList g_hBans;   // Ban
ArrayList g_hBanIds; // item index, row of g_hBans: every reskin has its own index
char g_sBansFrom[48];

/** Reads the list again. False: the file is there and has no list in it, so the built-in one is used. */
bool Bans_Load()
{
	if (g_hBans == null)
	{
		g_hBans = new ArrayList(sizeof(Ban));
		g_hBanIds = new ArrayList(2);
	}
	g_hBans.Clear();
	g_hBanIds.Clear();

	char path[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, path, sizeof(path), BANS_FILE);
	bool there = FileExists(path);
	if (there && Bans_Read(path))
	{
		return true;
	}

	g_hBans.Clear();
	g_hBanIds.Clear();
	g_sBansFrom = "built in";
	char id[12];
	for (int i = 0; i < MA_BAN_COUNT; i++)
	{
		IntToString(g_BanId[i], id, sizeof(id));
		Bans_Add(g_BanName[i], id, g_BanReason[i]);
	}
	return !there;
}

static bool Bans_Read(const char[] path)
{
	KeyValues kv = new KeyValues("weapon_bans");
	// An empty list is one too: then nothing is banned. A file without a version is not a list.
	if (!kv.ImportFromFile(path) || kv.GetNum("version", -1) < 0)
	{
		delete kv;
		return false;
	}
	FormatEx(g_sBansFrom, sizeof(g_sBansFrom), "titan.tf version %d", kv.GetNum("version"));
	char name[MA_BAN_NAME_LEN], ids[BANS_IDS_LEN], reason[MA_BAN_REASON_LEN];
	if (kv.GotoFirstSubKey())
	{
		do
		{
			kv.GetString("name", name, sizeof(name));
			kv.GetString("ids", ids, sizeof(ids));
			kv.GetString("reason", reason, sizeof(reason));
			Bans_Add(name, ids, reason);
		}
		while (kv.GotoNextKey());
	}
	delete kv;
	return true;
}

/** ids: item indexes with a space between them. */
static void Bans_Add(const char[] name, const char[] ids, const char[] reason)
{
	Ban ban;
	ban.id = -1;
	strcopy(ban.name, sizeof(ban.name), name);
	strcopy(ban.reason, sizeof(ban.reason), reason);
	int row = g_hBans.Length;
	int at, next, pair[2];
	char part[12];
	do
	{
		next = SplitString(ids[at], " ", part, sizeof(part));
		if (next == -1)
		{
			strcopy(part, sizeof(part), ids[at]); // the last one
		}
		at += next;
		pair[0] = StringToInt(part);
		pair[1] = row;
		if (pair[0] > 0 || StrEqual(part, "0")) // 0 is the bat
		{
			if (ban.id == -1)
			{
				ban.id = pair[0];
			}
			g_hBanIds.PushArray(pair);
		}
	}
	while (next != -1);
	if (ban.id != -1)
	{
		g_hBans.PushArray(ban);
	}
}

/** The row of a weapon's item index, -1: not banned. */
int Bans_Find(int itemIndex)
{
	int at = g_hBanIds.FindValue(itemIndex, 0);
	return at == -1 ? -1 : g_hBanIds.Get(at, 1);
}
