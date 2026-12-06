#include "register_types.h"
#include "brotato_ios_bridge.h"

#include "core/class_db.h"
#include "core/engine.h"

static BrotatoIOSBridge *ios_bridge_singleton = nullptr;

void register_brotato_ios_bridge_types() {
	ClassDB::register_class<BrotatoIOSBridge>();
	ios_bridge_singleton = memnew(BrotatoIOSBridge);
	Engine::get_singleton()->add_singleton(Engine::Singleton("BrotatoBridge", ios_bridge_singleton));
}

void unregister_brotato_ios_bridge_types() {
	if (ios_bridge_singleton) {
		memdelete(ios_bridge_singleton);
		ios_bridge_singleton = nullptr;
	}
}
