#include "brotato_ios_bridge.h"
#include "modules/brotato_steam_shim/brotato_steam_shim.h"

#include "core/engine.h"
#include "core/os/input.h"
#include "core/os/input_event.h"
#include "core/os/mutex.h"
#include "core/os/os.h"
#include "core/project_settings.h"
#include "scene/main/scene_tree.h"
#include "servers/visual_server.h"

#include <cmath>
#include <vector>

extern int g_brotato_fps_override;
extern int g_brotato_avoid_safe_area;

extern "C" {
void brotato_native_apply_display_fps(int fps);
void brotato_native_mark_boot_healthy(void);
void brotato_native_open_mod_manager(void);
void brotato_native_open_workshop(const char *url_utf8);
void brotato_native_get_initial_display_prefs(int *fps_out, int *physics_interp_out, int *fullscreen_expand_out);
int brotato_native_get_initial_avoid_safe_area(void);
void brotato_native_get_horizontal_safe_insets_px(float *left_px_out, float *right_px_out);
}

namespace {

enum QueuedOpType {
	OP_JOY_AXIS = 1,
	OP_JOY_BUTTON = 2,
	OP_KEY = 3,
	OP_FPS = 4,
	OP_STRETCH = 5,
	OP_DLC = 6,
	OP_SAFE_AREA = 7,
};

struct QueuedOp {
	QueuedOpType type;
	int a;
	int b;
	float f;
};

static Mutex g_queue_mutex;
static std::vector<QueuedOp> g_queue;
static int g_current_fps_mode = 60;
static bool g_current_phys_interp = false;
static int g_current_stretch_mode = 0; // 0 = IGNORE (full-screen fill), 1 = KEEP (centered 16:9), 2 = EXPAND
static uint64_t g_rendered_frames = 0;
static bool g_boot_marked_healthy = false;
static bool g_initial_prefs_applied = false;
static float g_last_safe_l = -1.0f;
static float g_last_safe_r = -1.0f;

static void apply_fps_on_main_thread(int fps, bool phys_interp) {
	int clamped = (fps >= 90) ? 120 : 60;
	g_current_fps_mode = clamped;
	g_current_phys_interp = (clamped > 60) && phys_interp;

	// Engine::set_target_fps patch reads g_brotato_fps_override so Brotato's
	// own 60 FPS cap cannot clamp 120 FPS mode back down to 60.
	g_brotato_fps_override = clamped;
	if (Engine::get_singleton()) {
		// On iOS CADisplayLink already paces VSync cleanly at 60Hz or 120Hz;
		// setting target_fps = 0 avoids sleep-loop micro-jitter against DisplayLink.
		Engine::get_singleton()->set_target_fps(0);
	}

	MainLoop *ml = OS::get_singleton() ? OS::get_singleton()->get_main_loop() : nullptr;
	SceneTree *tree = Object::cast_to<SceneTree>(ml);
	if (tree) {
		tree->set_physics_interpolation_enabled(g_current_phys_interp);
	}

	brotato_native_apply_display_fps(clamped);
}

static void apply_stretch_on_main_thread(int mode) {
	g_current_stretch_mode = mode;
	if (VisualServer::get_singleton()) {
		VisualServer::get_singleton()->set_default_clear_color(Color(0.0f, 0.0f, 0.0f, 1.0f));
	}
	MainLoop *ml = OS::get_singleton() ? OS::get_singleton()->get_main_loop() : nullptr;
	SceneTree *tree = Object::cast_to<SceneTree>(ml);
	if (tree) {
		SceneTree::StretchAspect aspect = SceneTree::STRETCH_ASPECT_IGNORE;
		if (mode == 1) {
			aspect = SceneTree::STRETCH_ASPECT_KEEP;
		} else if (mode == 2) {
			aspect = SceneTree::STRETCH_ASPECT_EXPAND;
		}
		tree->set_screen_stretch(SceneTree::STRETCH_MODE_2D, aspect, Size2(1920, 1080));
	}
}

static void push_op(const QueuedOp &op) {
	g_queue_mutex.lock();
	if (g_queue.size() < 256) {
		g_queue.push_back(op);
	}
	g_queue_mutex.unlock();
}

} // namespace

BrotatoIOSBridge *BrotatoIOSBridge::singleton = nullptr;

BrotatoIOSBridge::BrotatoIOSBridge() {
	singleton = this;
}

BrotatoIOSBridge::~BrotatoIOSBridge() {
	if (singleton == this) {
		singleton = nullptr;
	}
}

int BrotatoIOSBridge::get_target_fps_mode() const {
	return g_current_fps_mode;
}

void BrotatoIOSBridge::set_target_fps_mode(int p_fps) {
	brotato_bridge_set_target_fps(p_fps, p_fps > 60 ? 1 : 0);
}

int BrotatoIOSBridge::get_stretch_mode() const {
	return g_current_stretch_mode;
}

void BrotatoIOSBridge::set_stretch_mode(int p_mode) {
	brotato_bridge_set_fullscreen_stretch(p_mode);
}

void BrotatoIOSBridge::open_in_game_menu() {
	brotato_native_open_mod_manager();
}

void BrotatoIOSBridge::open_in_game_workshop() {
	brotato_native_open_workshop("https://steamcommunity.com/app/1942280/workshop/");
}

String BrotatoIOSBridge::get_compat_report_path() const {
	return "user://mods_compat_report.json";
}

void BrotatoIOSBridge::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_target_fps_mode"), &BrotatoIOSBridge::get_target_fps_mode);
	ClassDB::bind_method(D_METHOD("set_target_fps_mode", "fps"), &BrotatoIOSBridge::set_target_fps_mode);
	ClassDB::bind_method(D_METHOD("get_stretch_mode"), &BrotatoIOSBridge::get_stretch_mode);
	ClassDB::bind_method(D_METHOD("set_stretch_mode", "mode"), &BrotatoIOSBridge::set_stretch_mode);
	ClassDB::bind_method(D_METHOD("open_in_game_menu"), &BrotatoIOSBridge::open_in_game_menu);
	ClassDB::bind_method(D_METHOD("open_in_game_workshop"), &BrotatoIOSBridge::open_in_game_workshop);
	ClassDB::bind_method(D_METHOD("get_compat_report_path"), &BrotatoIOSBridge::get_compat_report_path);
}

extern "C" {

void brotato_bridge_set_target_fps(int fps, int physics_interp) {
	QueuedOp op;
	op.type = OP_FPS;
	op.a = fps;
	op.b = physics_interp;
	op.f = 0.0f;
	push_op(op);
}

void brotato_bridge_set_fullscreen_stretch(int stretch_mode) {
	QueuedOp op;
	op.type = OP_STRETCH;
	op.a = stretch_mode;
	op.b = 0;
	op.f = 0.0f;
	push_op(op);
}

void brotato_bridge_set_avoid_safe_area(int enabled) {
	QueuedOp op;
	op.type = OP_SAFE_AREA;
	op.a = enabled ? 1 : 0;
	op.b = 0;
	op.f = 0.0f;
	push_op(op);
}

void brotato_bridge_set_dlc_enabled(unsigned int app_id, int enabled) {
	QueuedOp op;
	op.type = OP_DLC;
	op.a = (int)app_id;
	op.b = enabled ? 1 : 0;
	op.f = 0.0f;
	push_op(op);
}

void brotato_bridge_set_steam_identity(unsigned long long steam_id, const char *persona_utf8) {
	if (BrotatoSteamShim::get_singleton()) {
		BrotatoSteamShim::get_singleton()->set_steam_identity(
				(uint64_t)steam_id,
				persona_utf8 ? String::utf8(persona_utf8) : String());
	}
}

void brotato_bridge_inject_joy_axis(int device, int axis, float value) {
	QueuedOp op;
	op.type = OP_JOY_AXIS;
	op.a = device;
	op.b = axis;
	op.f = value;
	push_op(op);
}

void brotato_bridge_inject_joy_button(int device, int button, int pressed) {
	QueuedOp op;
	op.type = OP_JOY_BUTTON;
	op.a = device;
	op.b = (button & 0xFFFF) | ((pressed ? 1 : 0) << 16);
	op.f = pressed ? 1.0f : 0.0f;
	push_op(op);
}

void brotato_bridge_inject_key(int scancode, int pressed) {
	QueuedOp op;
	op.type = OP_KEY;
	op.a = scancode;
	op.b = pressed ? 1 : 0;
	op.f = 0.0f;
	push_op(op);
}

int brotato_bridge_get_live_fps(void) {
	if (!Engine::get_singleton()) {
		return 0;
	}
	return (int)Engine::get_singleton()->get_frames_per_second();
}

void brotato_bridge_on_frame_tick(void) {
	if (!g_initial_prefs_applied && OS::get_singleton() && OS::get_singleton()->get_main_loop()) {
		g_initial_prefs_applied = true;
		int fps = 60, interp = 1, stretch_mode = 0;
		brotato_native_get_initial_display_prefs(&fps, &interp, &stretch_mode);
		g_brotato_avoid_safe_area = brotato_native_get_initial_avoid_safe_area() ? 1 : 0;
		brotato_native_get_horizontal_safe_insets_px(&g_last_safe_l, &g_last_safe_r);
		apply_fps_on_main_thread(fps, interp != 0);
		apply_stretch_on_main_thread(stretch_mode);
	} else if (g_initial_prefs_applied && g_brotato_avoid_safe_area && (g_rendered_frames % 15 == 0)) {
		float cur_l = 0.0f, cur_r = 0.0f;
		brotato_native_get_horizontal_safe_insets_px(&cur_l, &cur_r);
		if (std::fabs(cur_l - g_last_safe_l) > 0.5f || std::fabs(cur_r - g_last_safe_r) > 0.5f) {
			g_last_safe_l = cur_l;
			g_last_safe_r = cur_r;
			apply_stretch_on_main_thread(g_current_stretch_mode);
		}
	}

	std::vector<QueuedOp> local_ops;
	g_queue_mutex.lock();
	if (!g_queue.empty()) {
		local_ops.swap(g_queue);
	}
	g_queue_mutex.unlock();

	Input *inp = Input::get_singleton();
	for (size_t i = 0; i < local_ops.size(); i++) {
		const QueuedOp &op = local_ops[i];
		switch (op.type) {
			case OP_JOY_AXIS: {
				if (inp) {
					Ref<InputEventJoypadMotion> ev;
					ev.instance();
					ev->set_device(op.a);
					ev->set_axis(op.b);
					ev->set_axis_value(op.f);
					inp->parse_input_event(ev);
				}
			} break;
			case OP_JOY_BUTTON: {
				if (inp) {
					Ref<InputEventJoypadButton> ev;
					ev.instance();
					ev->set_device(op.a);
					ev->set_button_index(op.b & 0xFFFF);
					bool pressed = ((op.b >> 16) & 1) != 0;
					ev->set_pressed(pressed);
					ev->set_pressure(pressed ? 1.0f : 0.0f);
					inp->parse_input_event(ev);
				}
			} break;
			case OP_KEY: {
				if (inp) {
					Ref<InputEventKey> ev;
					ev.instance();
					ev->set_scancode((uint32_t)op.a);
					ev->set_physical_scancode((uint32_t)op.a);
					ev->set_pressed(op.b != 0);
					ev->set_echo(false);
					inp->parse_input_event(ev);
				}
			} break;
			case OP_FPS: {
				apply_fps_on_main_thread(op.a, op.b != 0);
			} break;
			case OP_STRETCH: {
				apply_stretch_on_main_thread(op.a);
			} break;
			case OP_SAFE_AREA: {
				g_brotato_avoid_safe_area = op.a ? 1 : 0;
				brotato_native_get_horizontal_safe_insets_px(&g_last_safe_l, &g_last_safe_r);
				apply_stretch_on_main_thread(g_current_stretch_mode);
			} break;
			case OP_DLC: {
				if (BrotatoSteamShim::get_singleton()) {
					BrotatoSteamShim::get_singleton()->set_dlc_enabled((uint32_t)op.a, op.b != 0);
				}
			} break;
		}
	}

	g_rendered_frames++;
	if (!g_boot_marked_healthy && g_rendered_frames >= 90) {
		g_boot_marked_healthy = true;
		brotato_native_mark_boot_healthy();
	}
}

} // extern "C"
