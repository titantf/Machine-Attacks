// Generated from weapon-bans.json by tools/gen_include.py. Do not edit; run the script.
#if defined _ma_weapon_bans_list_included
 #endinput
#endif
#define _ma_weapon_bans_list_included

#define MA_BAN_COUNT 4
#define MA_BAN_NAME_LEN 64
#define MA_BAN_REASON_LEN 192

int g_BanId[MA_BAN_COUNT] = {752, 441, 526, 30665};
int g_BanSlot[MA_BAN_COUNT] = {0, 0, 0, 0};
int g_BanStockId[MA_BAN_COUNT] = {14, 18, 14, 14};
int g_BanStockClip[MA_BAN_COUNT] = {-1, 4, -1, -1};
int g_BanStockAmmo[MA_BAN_COUNT] = {25, 20, 25, 25};
char g_BanStockClass[MA_BAN_COUNT][64] = {"tf_weapon_sniperrifle", "tf_weapon_rocketlauncher", "tf_weapon_sniperrifle", "tf_weapon_sniperrifle"};
char g_BanName[MA_BAN_COUNT][MA_BAN_NAME_LEN] = {"Hitman's Heatmaker", "Cow Mangler 5000", "Machina", "Shooting Star"};
char g_BanClass[MA_BAN_COUNT][16] = {"Sniper", "Soldier", "Sniper", "Sniper"};
char g_BanReason[MA_BAN_COUNT][MA_BAN_REASON_LEN] = {"With max firing speed and extra bullets per shot, its Focus fires so many shots that everyone else on the server crashes.", "Players used its upgrades to crash other players' games on purpose.", "Banned on the old Machine Attacks servers together with the Heatmaker. No crash report is on file, so it stays banned until it is tested.", "It is a reskin of the Machina and can crash the server the same way on Machine Attacks maps."};
