#include "brotato_steam_shim.h"

#include "core/io/json.h"
#include "core/os/file_access.h"
#include "core/os/os.h"

extern "C" {
void brotato_native_open_workshop(const char *url_utf8);
void brotato_native_get_steam_identity(uint64_t *steam_id_out, char *persona_buf, int persona_buf_len);
void brotato_native_get_dlc_flags(int *abyssal_out, int *primal_out);
}

BrotatoSteamShim *BrotatoSteamShim::singleton = nullptr;

static const char *kAchievementsFile = "user://steam_achievements.json";

BrotatoSteamShim::BrotatoSteamShim() {
	singleton = this;
	state_loaded = false;
	dlc_abyssal_enabled = true;
	dlc_primal_enabled = true;
	steam_id = 76561198001942280ULL;
	persona_name = "Brotato-iOS";
}

BrotatoSteamShim::~BrotatoSteamShim() {
	if (singleton == this) {
		singleton = nullptr;
	}
}

void BrotatoSteamShim::_ensure_loaded() {
	if (state_loaded) {
		return;
	}
	state_loaded = true;

	int ab = 1, pr = 1;
	brotato_native_get_dlc_flags(&ab, &pr);
	dlc_abyssal_enabled = (ab != 0);
	dlc_primal_enabled = (pr != 0);

	uint64_t sid = 0;
	char pbuf[128] = { 0 };
	brotato_native_get_steam_identity(&sid, pbuf, (int)sizeof(pbuf));
	if (sid != 0) {
		steam_id = sid;
	}
	if (pbuf[0] != 0) {
		persona_name = String::utf8(pbuf);
	}

	Error err = OK;
	FileAccess *f = FileAccess::open(kAchievementsFile, FileAccess::READ, &err);
	if (err == OK && f) {
		String txt = f->get_as_utf8_string();
		f->close();
		memdelete(f);
		Variant parsed;
		String perr;
		int pline = 0;
		if (JSON::parse(txt, parsed, perr, pline) == OK && parsed.get_type() == Variant::DICTIONARY) {
			Dictionary root = parsed;
			if (root.has("achievements") && root["achievements"].get_type() == Variant::DICTIONARY) {
				achievements = root["achievements"];
			}
			if (root.has("int_stats") && root["int_stats"].get_type() == Variant::DICTIONARY) {
				int_stats = root["int_stats"];
			}
			if (root.has("float_stats") && root["float_stats"].get_type() == Variant::DICTIONARY) {
				float_stats = root["float_stats"];
			}
		}
	}
}

void BrotatoSteamShim::_save_state() {
	Dictionary root;
	root["achievements"] = achievements;
	root["int_stats"] = int_stats;
	root["float_stats"] = float_stats;

	Error err = OK;
	FileAccess *f = FileAccess::open(kAchievementsFile, FileAccess::WRITE, &err);
	if (err == OK && f) {
		f->store_string(JSON::print(root, "  "));
		f->close();
		memdelete(f);
	}
}

void BrotatoSteamShim::set_dlc_enabled(uint32_t p_app_id, bool p_enabled) {
	if (p_app_id == 2868390) {
		dlc_abyssal_enabled = p_enabled;
	} else if (p_app_id == 4498220) {
		dlc_primal_enabled = p_enabled;
	}
}

bool BrotatoSteamShim::get_dlc_enabled(uint32_t p_app_id) const {
	if (p_app_id == 2868390) {
		return dlc_abyssal_enabled;
	}
	if (p_app_id == 4498220) {
		return dlc_primal_enabled;
	}
	return true;
}

void BrotatoSteamShim::set_steam_identity(uint64_t p_steam_id, const String &p_persona) {
	if (p_steam_id != 0) {
		steam_id = p_steam_id;
	}
	if (!p_persona.empty()) {
		persona_name = p_persona;
	}
}

Dictionary BrotatoSteamShim::steamInit(bool p_retrieve_stats) {
	_ensure_loaded();
	Dictionary res;
	res["status"] = 1;
	res["verbal"] = "Steamworks active (Brotato-iOS SteamShim).";
	return res;
}

Dictionary BrotatoSteamShim::steamInitEx(bool p_retrieve_stats) {
	_ensure_loaded();
	Dictionary res;
	res["status"] = 0; // GodotSteam steamInitEx status 0 == OK
	res["verbal"] = "";
	return res;
}

bool BrotatoSteamShim::restartAppIfNecessary(uint32_t p_app_id) {
	return false;
}

bool BrotatoSteamShim::isSteamRunning() {
	return true;
}

bool BrotatoSteamShim::isSubscribed() {
	return true;
}

bool BrotatoSteamShim::isSubscribedApp(uint32_t p_app_id) {
	_ensure_loaded();
	if (p_app_id == 1942280) {
		return true;
	}
	if (p_app_id == 2868390) {
		return dlc_abyssal_enabled;
	}
	if (p_app_id == 4498220) {
		return dlc_primal_enabled;
	}
	return true;
}

bool BrotatoSteamShim::isDLCInstalled(uint32_t p_app_id) {
	return isSubscribedApp(p_app_id);
}

bool BrotatoSteamShim::loggedOn() {
	return true;
}

uint64_t BrotatoSteamShim::getSteamID() {
	_ensure_loaded();
	return steam_id;
}

String BrotatoSteamShim::getPersonaName() {
	_ensure_loaded();
	return persona_name;
}

String BrotatoSteamShim::getFriendPersonaName(uint64_t p_steam_id) {
	_ensure_loaded();
	return persona_name;
}

String BrotatoSteamShim::getCurrentGameLanguage() {
	String loc = OS::get_singleton() ? OS::get_singleton()->get_locale().to_lower() : String("en");
	if (loc.begins_with("zh_tw") || loc.begins_with("zh_hk") || loc.begins_with("zh_mo") || loc.find("hant") != -1) {
		return "tchinese";
	}
	if (loc.begins_with("zh")) {
		return "schinese";
	}
	if (loc.begins_with("ja")) {
		return "japanese";
	}
	if (loc.begins_with("ko")) {
		return "koreana";
	}
	if (loc.begins_with("fr")) {
		return "french";
	}
	if (loc.begins_with("de")) {
		return "german";
	}
	if (loc.begins_with("es")) {
		return "spanish";
	}
	if (loc.begins_with("pt")) {
		return "brazilian";
	}
	if (loc.begins_with("ru")) {
		return "russian";
	}
	if (loc.begins_with("pl")) {
		return "polish";
	}
	if (loc.begins_with("it")) {
		return "italian";
	}
	if (loc.begins_with("tr")) {
		return "turkish";
	}
	return "english";
}

String BrotatoSteamShim::getAvailableGameLanguages() {
	return "english,schinese,tchinese,japanese,koreana,french,german,spanish,brazilian,russian,polish,italian,turkish";
}

int BrotatoSteamShim::getAppID() {
	return 1942280;
}

void BrotatoSteamShim::run_callbacks() {
}

bool BrotatoSteamShim::requestCurrentStats() {
	_ensure_loaded();
	return true;
}

Dictionary BrotatoSteamShim::getAchievement(const String &p_name) {
	_ensure_loaded();
	Dictionary d;
	d["ret"] = true;
	d["achieved"] = achievements.has(p_name) ? bool(achievements[p_name]) : false;
	return d;
}

bool BrotatoSteamShim::setAchievement(const String &p_name) {
	_ensure_loaded();
	achievements[p_name] = true;
	_save_state();
	return true;
}

bool BrotatoSteamShim::clearAchievement(const String &p_name) {
	_ensure_loaded();
	achievements[p_name] = false;
	_save_state();
	return true;
}

bool BrotatoSteamShim::storeStats() {
	_ensure_loaded();
	_save_state();
	return true;
}

bool BrotatoSteamShim::resetAllStats(bool p_achievements_too) {
	_ensure_loaded();
	int_stats.clear();
	float_stats.clear();
	if (p_achievements_too) {
		achievements.clear();
	}
	_save_state();
	return true;
}

int BrotatoSteamShim::getStatInt(const String &p_name) {
	_ensure_loaded();
	return int_stats.has(p_name) ? int(int_stats[p_name]) : 0;
}

bool BrotatoSteamShim::setStatInt(const String &p_name, int p_value) {
	_ensure_loaded();
	int_stats[p_name] = p_value;
	return true;
}

float BrotatoSteamShim::getStatFloat(const String &p_name) {
	_ensure_loaded();
	return float_stats.has(p_name) ? float(float_stats[p_name]) : 0.0f;
}

bool BrotatoSteamShim::setStatFloat(const String &p_name, float p_value) {
	_ensure_loaded();
	float_stats[p_name] = p_value;
	return true;
}

void BrotatoSteamShim::activateGameOverlay(const String &p_dialog) {
	brotato_native_open_workshop("https://steamcommunity.com/app/1942280/workshop/");
}

void BrotatoSteamShim::activateGameOverlayToWebPage(const String &p_url, int p_mode) {
	brotato_native_open_workshop(p_url.utf8().get_data());
}

void BrotatoSteamShim::activateGameOverlayToStore(uint32_t p_app_id, int p_flag) {
}

Array BrotatoSteamShim::getSubscribedItems() {
	// BrotatoAutoCompat normalizes and feeds ALL active Workshop + Nexus + LCModHub mods
	// via --mods-path so GodotModLoader loads each mod once without duplicate mounting.
	return Array();
}

uint32_t BrotatoSteamShim::getNumSubscribedItems() {
	return 0;
}

Dictionary BrotatoSteamShim::getItemInstallInfo(uint64_t p_file_id) {
	Dictionary d;
	d["ret"] = false;
	d["size"] = 0;
	d["folder"] = "";
	d["timestamp"] = 0;
	return d;
}

uint32_t BrotatoSteamShim::getItemState(uint64_t p_file_id) {
	return 0;
}

bool BrotatoSteamShim::isCloudEnabledForApp() {
	return false;
}

bool BrotatoSteamShim::isCloudEnabledForAccount() {
	return false;
}

void BrotatoSteamShim::_bind_methods() {
	ClassDB::bind_method(D_METHOD("steamInit", "retrieve_stats"), &BrotatoSteamShim::steamInit, DEFVAL(true));
	ClassDB::bind_method(D_METHOD("steamInitEx", "retrieve_stats"), &BrotatoSteamShim::steamInitEx, DEFVAL(true));
	ClassDB::bind_method(D_METHOD("restartAppIfNecessary", "app_id"), &BrotatoSteamShim::restartAppIfNecessary, DEFVAL(1942280));
	ClassDB::bind_method(D_METHOD("isSteamRunning"), &BrotatoSteamShim::isSteamRunning);
	ClassDB::bind_method(D_METHOD("isSubscribed"), &BrotatoSteamShim::isSubscribed);
	ClassDB::bind_method(D_METHOD("isSubscribedApp", "app_id"), &BrotatoSteamShim::isSubscribedApp);
	ClassDB::bind_method(D_METHOD("isDLCInstalled", "app_id"), &BrotatoSteamShim::isDLCInstalled);
	ClassDB::bind_method(D_METHOD("loggedOn"), &BrotatoSteamShim::loggedOn);
	ClassDB::bind_method(D_METHOD("getSteamID"), &BrotatoSteamShim::getSteamID);
	ClassDB::bind_method(D_METHOD("getPersonaName"), &BrotatoSteamShim::getPersonaName);
	ClassDB::bind_method(D_METHOD("getFriendPersonaName", "steam_id"), &BrotatoSteamShim::getFriendPersonaName);
	ClassDB::bind_method(D_METHOD("getCurrentGameLanguage"), &BrotatoSteamShim::getCurrentGameLanguage);
	ClassDB::bind_method(D_METHOD("getAvailableGameLanguages"), &BrotatoSteamShim::getAvailableGameLanguages);
	ClassDB::bind_method(D_METHOD("getAppID"), &BrotatoSteamShim::getAppID);
	ClassDB::bind_method(D_METHOD("run_callbacks"), &BrotatoSteamShim::run_callbacks);

	ClassDB::bind_method(D_METHOD("requestCurrentStats"), &BrotatoSteamShim::requestCurrentStats);
	ClassDB::bind_method(D_METHOD("getAchievement", "name"), &BrotatoSteamShim::getAchievement);
	ClassDB::bind_method(D_METHOD("setAchievement", "name"), &BrotatoSteamShim::setAchievement);
	ClassDB::bind_method(D_METHOD("clearAchievement", "name"), &BrotatoSteamShim::clearAchievement);
	ClassDB::bind_method(D_METHOD("storeStats"), &BrotatoSteamShim::storeStats);
	ClassDB::bind_method(D_METHOD("resetAllStats", "achievements_too"), &BrotatoSteamShim::resetAllStats, DEFVAL(true));
	ClassDB::bind_method(D_METHOD("getStatInt", "name"), &BrotatoSteamShim::getStatInt);
	ClassDB::bind_method(D_METHOD("setStatInt", "name", "value"), &BrotatoSteamShim::setStatInt);
	ClassDB::bind_method(D_METHOD("getStatFloat", "name"), &BrotatoSteamShim::getStatFloat);
	ClassDB::bind_method(D_METHOD("setStatFloat", "name", "value"), &BrotatoSteamShim::setStatFloat);

	ClassDB::bind_method(D_METHOD("activateGameOverlay", "dialog"), &BrotatoSteamShim::activateGameOverlay, DEFVAL(""));
	ClassDB::bind_method(D_METHOD("activateGameOverlayToWebPage", "url", "mode"), &BrotatoSteamShim::activateGameOverlayToWebPage, DEFVAL(0));
	ClassDB::bind_method(D_METHOD("activateGameOverlayToStore", "app_id", "flag"), &BrotatoSteamShim::activateGameOverlayToStore, DEFVAL(0), DEFVAL(0));
	ClassDB::bind_method(D_METHOD("getSubscribedItems"), &BrotatoSteamShim::getSubscribedItems);
	ClassDB::bind_method(D_METHOD("getNumSubscribedItems"), &BrotatoSteamShim::getNumSubscribedItems);
	ClassDB::bind_method(D_METHOD("getItemInstallInfo", "file_id"), &BrotatoSteamShim::getItemInstallInfo);
	ClassDB::bind_method(D_METHOD("getItemState", "file_id"), &BrotatoSteamShim::getItemState);
	ClassDB::bind_method(D_METHOD("isCloudEnabledForApp"), &BrotatoSteamShim::isCloudEnabledForApp);
	ClassDB::bind_method(D_METHOD("isCloudEnabledForAccount"), &BrotatoSteamShim::isCloudEnabledForAccount);
}
