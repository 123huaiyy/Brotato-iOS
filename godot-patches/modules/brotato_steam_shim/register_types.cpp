#include "register_types.h"
#include "brotato_steam_shim.h"

#include "core/class_db.h"
#include "core/engine.h"

static BrotatoSteamShim *steam_shim_singleton = nullptr;

void register_brotato_steam_shim_types() {
	ClassDB::register_class<BrotatoSteamShim>();
	steam_shim_singleton = memnew(BrotatoSteamShim);
	Engine::get_singleton()->add_singleton(Engine::Singleton("Steam", steam_shim_singleton));
}

void unregister_brotato_steam_shim_types() {
	if (steam_shim_singleton) {
		memdelete(steam_shim_singleton);
		steam_shim_singleton = nullptr;
	}
}
