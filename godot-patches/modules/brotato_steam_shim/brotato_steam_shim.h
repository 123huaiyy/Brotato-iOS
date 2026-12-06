#ifndef BROTATO_STEAM_SHIM_H
#define BROTATO_STEAM_SHIM_H

#include "core/dictionary.h"
#include "core/object.h"
#include "core/variant.h"

class BrotatoSteamShim : public Object {
	GDCLASS(BrotatoSteamShim, Object);

	static BrotatoSteamShim *singleton;

	Dictionary achievements;
	Dictionary int_stats;
	Dictionary float_stats;
	bool state_loaded;

	bool dlc_abyssal_enabled;
	bool dlc_primal_enabled;
	uint64_t steam_id;
	String persona_name;

	void _ensure_loaded();
	void _save_state();

protected:
	static void _bind_methods();

public:
	static BrotatoSteamShim *get_singleton() { return singleton; }

	BrotatoSteamShim();
	~BrotatoSteamShim();

	void set_dlc_enabled(uint32_t p_app_id, bool p_enabled);
	bool get_dlc_enabled(uint32_t p_app_id) const;
	void set_steam_identity(uint64_t p_steam_id, const String &p_persona);

	// GodotSteam compatible API surface
	Dictionary steamInit(bool p_retrieve_stats = true);
	Dictionary steamInitEx(bool p_retrieve_stats = true);
	bool restartAppIfNecessary(uint32_t p_app_id = 1942280);
	bool isSteamRunning();
	bool isSubscribed();
	bool isSubscribedApp(uint32_t p_app_id);
	bool isDLCInstalled(uint32_t p_app_id);
	bool loggedOn();
	uint64_t getSteamID();
	String getPersonaName();
	String getFriendPersonaName(uint64_t p_steam_id);
	String getCurrentGameLanguage();
	String getAvailableGameLanguages();
	int getAppID();
	void run_callbacks();

	// Achievements & stats
	bool requestCurrentStats();
	Dictionary getAchievement(const String &p_name);
	bool setAchievement(const String &p_name);
	bool clearAchievement(const String &p_name);
	bool storeStats();
	bool resetAllStats(bool p_achievements_too = true);
	int getStatInt(const String &p_name);
	bool setStatInt(const String &p_name, int p_value);
	float getStatFloat(const String &p_name);
	bool setStatFloat(const String &p_name, float p_value);

	// Overlay & Workshop
	void activateGameOverlay(const String &p_dialog = "");
	void activateGameOverlayToWebPage(const String &p_url, int p_mode = 0);
	void activateGameOverlayToStore(uint32_t p_app_id = 0, int p_flag = 0);
	Array getSubscribedItems();
	uint32_t getNumSubscribedItems();
	Dictionary getItemInstallInfo(uint64_t p_file_id);
	uint32_t getItemState(uint64_t p_file_id);
	bool isCloudEnabledForApp();
	bool isCloudEnabledForAccount();
};

#endif // BROTATO_STEAM_SHIM_H
