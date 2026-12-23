// titan-mvm: a gun fires at most 3 times its bullets on every map of the MvM servers, for players and robots, with the
// same damage (titantf/titan#1453). bullet-limit.sp does it and says how and why.
//
// On Machine Attacks maps ma-weapon-bans has the same limit. While it runs this one takes its own off every player and
// waits, so a gun is never limited twice. ma-weapon-bans starts a second after it loads, which leaves time for that.

#undef REQUIRE_PLUGIN
#include <tf2attributes>
#define REQUIRE_PLUGIN

#define BULLETS_MOST 3.0
#define BULLETS_MA_PLUGIN "disabled/ma-weapon-bans.smx"

// For bullet-limit.sp: titan's chat tag instead of its own.
#define BULLETS_PRINT Titan_PrintToChat
#define BULLETS_CHAT_TAG ""

/** For bullet-limit.sp. */
float Bullets_Limit()
{
	Handle plugin = FindPluginByFile(BULLETS_MA_PLUGIN);
	if (plugin != null && GetPluginStatus(plugin) == Plugin_Running)
	{
		return 0.0;
	}
	return Mvm_IsMvM() ? BULLETS_MOST : 0.0;
}
