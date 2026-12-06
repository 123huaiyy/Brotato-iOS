#ifndef BROTATO_NATIVE_BRIDGE_H
#define BROTATO_NATIVE_BRIDGE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Called by Swift -> Godot C++ engine
void brotato_bridge_set_target_fps(int fps, int physics_interp);
void brotato_bridge_set_fullscreen_stretch(int expand);
void brotato_bridge_set_avoid_safe_area(int enabled);
void brotato_bridge_set_dlc_enabled(unsigned int app_id, int enabled);
void brotato_bridge_set_steam_identity(unsigned long long steam_id, const char *persona_utf8);
void brotato_bridge_inject_joy_axis(int device, int axis, float value);
void brotato_bridge_inject_joy_button(int device, int button, int pressed);
void brotato_bridge_inject_key(int scancode, int pressed);
int brotato_bridge_get_live_fps(void);
void brotato_godot_view_set_fps(int fps);

// Native iOS memory telemetry helper for SwiftUI FPS/RAM pill
void brotato_get_memory_stats(uint64_t *footprint_bytes_out, uint64_t *available_bytes_out);

#ifdef __cplusplus
}
#endif

#endif // BROTATO_NATIVE_BRIDGE_H
