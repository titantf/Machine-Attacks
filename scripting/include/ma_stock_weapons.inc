// The stock weapon of each class and slot, given in place of a banned one.
#if defined _ma_stock_weapons_included
 #endinput
#endif
#define _ma_stock_weapons_included

enum struct Stock
{
	TFClassType who;
	int slot;
	int id;   // TF2 item index
	int clip; // -1: the weapon has none
	int ammo; // in reserve, -1: none
	char entity[32];
}

Stock g_Stock[] = {
	{TFClass_Scout, 0, 13, 6, 32, "tf_weapon_scattergun"},
	{TFClass_Scout, 1, 23, 12, 36, "tf_weapon_pistol_scout"},
	{TFClass_Scout, 2, 0, -1, -1, "tf_weapon_bat"},
	{TFClass_Soldier, 0, 18, 4, 20, "tf_weapon_rocketlauncher"},
	{TFClass_Soldier, 1, 10, 6, 32, "tf_weapon_shotgun_soldier"},
	{TFClass_Soldier, 2, 6, -1, -1, "tf_weapon_shovel"},
	{TFClass_Pyro, 0, 21, -1, 200, "tf_weapon_flamethrower"},
	{TFClass_Pyro, 1, 12, 6, 32, "tf_weapon_shotgun_pyro"},
	{TFClass_Pyro, 2, 2, -1, -1, "tf_weapon_fireaxe"},
	{TFClass_DemoMan, 0, 19, 4, 16, "tf_weapon_grenadelauncher"},
	{TFClass_DemoMan, 1, 20, 8, 24, "tf_weapon_pipebomblauncher"},
	{TFClass_DemoMan, 2, 1, -1, -1, "tf_weapon_bottle"},
	{TFClass_Heavy, 0, 15, -1, 200, "tf_weapon_minigun"},
	{TFClass_Heavy, 1, 11, 6, 32, "tf_weapon_shotgun_hwg"},
	{TFClass_Heavy, 2, 5, -1, -1, "tf_weapon_fists"},
	{TFClass_Engineer, 0, 9, 6, 32, "tf_weapon_shotgun_primary"},
	{TFClass_Engineer, 1, 22, 12, 200, "tf_weapon_pistol"},
	{TFClass_Engineer, 2, 7, -1, -1, "tf_weapon_wrench"},
	{TFClass_Medic, 0, 17, 40, 150, "tf_weapon_syringegun_medic"},
	{TFClass_Medic, 1, 29, -1, -1, "tf_weapon_medigun"},
	{TFClass_Medic, 2, 8, -1, -1, "tf_weapon_bonesaw"},
	{TFClass_Sniper, 0, 14, -1, 25, "tf_weapon_sniperrifle"},
	{TFClass_Sniper, 1, 16, 25, 75, "tf_weapon_smg"},
	{TFClass_Sniper, 2, 3, -1, -1, "tf_weapon_club"},
	{TFClass_Spy, 0, 24, 6, 24, "tf_weapon_revolver"},
	{TFClass_Spy, 2, 4, -1, -1, "tf_weapon_knife"}
};

/** The row of a class's stock weapon, -1: it has none in this slot (a sapper). */
int Stock_Find(TFClassType who, int slot)
{
	for (int i = 0; i < sizeof(g_Stock); i++)
	{
		if (g_Stock[i].who == who && g_Stock[i].slot == slot)
		{
			return i;
		}
	}
	return -1;
}
