#ifndef BROTATO_IOS_BRIDGE_H
#define BROTATO_IOS_BRIDGE_H

#include "core/object.h"
#include "core/variant.h"

class BrotatoIOSBridge : public Object {
	GDCLASS(BrotatoIOSBridge, Object);

	static BrotatoIOSBridge *singleton;

protected:
	static void _bind_methods();

public:
	static BrotatoIOSBridge *get_singleton() { return singleton; }

	BrotatoIOSBridge();
	~BrotatoIOSBridge();

	int get_target_fps_mode() const;
	void set_target_fps_mode(int p_fps);
	int get_stretch_mode() const;
	void set_stretch_mode(int p_mode);
	void open_in_game_menu();
	void open_in_game_workshop();
	String get_compat_report_path() const;
};

#define BROTATO_EXPORT __attribute__((visibility("default")))

extern "C" {
BROTATO_EXPORT void brotato_bridge_set_target_fps(int fps, int physics_interp);
BROTATO_EXPORT void brotato_bridge_set_fullscreen_stretch(int stretch_mode);
BROTATO_EXPORT void brotato_bridge_set_avoid_safe_area(int enabled);
BROTATO_EXPORT void brotato_bridge_set_dlc_enabled(unsigned int app_id, int enabled);
BROTATO_EXPORT void brotato_bridge_set_steam_identity(unsigned long long steam_id, const char *persona_utf8);
BROTATO_EXPORT void brotato_bridge_inject_joy_axis(int device, int axis, float value);
BROTATO_EXPORT void brotato_bridge_inject_joy_button(int device, int button, int pressed);
BROTATO_EXPORT void brotato_bridge_inject_key(int scancode, int pressed);
BROTATO_EXPORT int brotato_bridge_get_live_fps(void);
BROTATO_EXPORT void brotato_bridge_on_frame_tick(void);
}

#endif // BROTATO_IOS_BRIDGE_H
