#!/usr/bin/env python3
"""
Deterministic patcher for upstream Godot 3.x (3.7.dev) targeting Brotato-iOS.
Patches applied:
  1. Custom C++ modules: brotato_steam_shim ("Steam" singleton) & brotato_ios_bridge ("BrotatoBridge" singleton).
  2. core/project_settings.cpp: load & redirect override.cfg to <Documents>/override.cfg (writable on iOS).
  3. core/io/file_access_pack.h/.cpp: O(1) case-insensitive & backslash-normalized res:// lookup for PC mods.
  4. core/engine.cpp: respect user 60/120 FPS override against Brotato's 60 FPS cap.
  5. platform/iphone/godot_view.h/.mm: dynamic 60Hz / 120Hz ProMotion CADisplayLink switcher.
  6. platform/iphone/godot_view_renderer.mm: invoke brotato_bridge_on_frame_tick() per rendered frame.
  7. platform/iphone/view_controller.mm: attach SwiftUI overlay & enforce edge gesture deferral.
  8. platform/iphone/app_delegate.mm: LiveContainer-safe classic UIWindow fallback alongside UIScene.
  9. platform/iphone/godot_iphone.mm: pre-boot BrotatoAutoCompat + --main-pack / --mods-path / --configs-path + iOS ProjectSettings defaults.
"""

import os
import shutil
import sys
from pathlib import Path


def replace_once(path: Path, old: str, new: str, label: str) -> None:
    text = path.read_text(encoding="utf-8")
    if new in text:
        print(f"  [SKIP] {label} already applied in {path.name}")
        return
    count = text.count(old)
    if count != 1:
        raise RuntimeError(
            f"[FAIL] {label}: expected 1 occurrence in {path}, found {count}.\n"
            f"Target snippet:\n{old[:240]}"
        )
    path.write_text(text.replace(old, new, 1), encoding="utf-8", newline="\n")
    print(f"  [OK]   {label}")


def copy_modules(patches_root: Path, godot_root: Path) -> None:
    src_modules = patches_root / "modules"
    dst_modules = godot_root / "modules"
    for mod_name in ("brotato_steam_shim", "brotato_ios_bridge"):
        src = src_modules / mod_name
        dst = dst_modules / mod_name
        if dst.exists():
            shutil.rmtree(dst)
        shutil.copytree(src, dst)
        print(f"  [OK]   Copied module {mod_name}")


def patch_project_settings(godot_root: Path) -> None:
    p = godot_root / "core" / "project_settings.cpp"

    # 1. Load user_data_dir/override.cfg whenever main_pack loads successfully
    replace_once(
        p,
        """\t\tif (err == OK && !p_ignore_override) {
\t\t\t// Load override from location of the main pack
\t\t\t// Optional, we don't mind if it fails
\t\t\t_load_settings_text(p_main_pack.get_base_dir().plus_file("override.cfg"));
\t\t}""",
        """\t\tif (err == OK && !p_ignore_override) {
\t\t\t// Load override from location of the main pack
\t\t\t// Optional, we don't mind if it fails
\t\t\t_load_settings_text(p_main_pack.get_base_dir().plus_file("override.cfg"));
\t\t\t// Brotato-iOS: also load writable Documents/override.cfg for GodotModLoader global classes
\t\t\tString user_dir = OS::get_singleton() ? OS::get_singleton()->get_user_data_dir() : String();
\t\t\tif (!user_dir.empty()) {
\t\t\t\t_load_settings_text(user_dir.plus_file("override.cfg"));
\t\t\t}
\t\t}""",
        "project_settings: load Documents/override.cfg",
    )

    # 2. Redirect read-only override.cfg writes to user_data_dir/override.cfg
    replace_once(
        p,
        """\tif (p_path.ends_with(".godot") || p_path.ends_with("override.cfg")) {
\t\treturn _save_settings_text(p_path, props, p_custom, custom_features);
\t}""",
        """\tif (p_path.ends_with(".godot") || p_path.ends_with("override.cfg")) {
\t\tString save_path = p_path;
#ifdef IPHONE_ENABLED
\t\tif (p_path.ends_with("override.cfg")) {
\t\t\tString user_dir = OS::get_singleton() ? OS::get_singleton()->get_user_data_dir() : String();
\t\t\tif (!user_dir.empty() && !p_path.begins_with("user://") && !p_path.begins_with(user_dir)) {
\t\t\t\tsave_path = user_dir.plus_file("override.cfg");
\t\t\t}
\t\t}
#endif
\t\treturn _save_settings_text(save_path, props, p_custom, custom_features);
\t}""",
        "project_settings: redirect override.cfg writes to Documents",
    )


def patch_file_access_pack(godot_root: Path) -> None:
    hdr = godot_root / "core" / "io" / "file_access_pack.h"
    cpp = godot_root / "core" / "io" / "file_access_pack.cpp"

    replace_once(
        hdr,
        """\tstruct PackedFile {
\t\tString pack;
\t\tuint64_t offset; //if offset is ZERO, the file was ERASED
\t\tuint64_t size;
\t\tuint8_t md5[16];
\t\tPackSource *src;
\t};""",
        """\tstruct PackedFile {
\t\tString pack;
\t\tString orig_path;
\t\tuint64_t offset; //if offset is ZERO, the file was ERASED
\t\tuint64_t size;
\t\tuint8_t md5[16];
\t\tPackSource *src;
\t};""",
        "file_access_pack.h: PackedFile::orig_path",
    )

    replace_once(
        hdr,
        """\tMap<PathMD5, PackedFile> files;""",
        """\tMap<PathMD5, PackedFile> files;
\tMap<PathMD5, PackedFile> files_lower;""",
        "file_access_pack.h: PackedData::files_lower",
    )

    replace_once(
        hdr,
        """FileAccess *PackedData::try_open_path(const String &p_path) {
\tPathMD5 pmd5(p_path.md5_buffer());
\tMap<PathMD5, PackedFile>::Element *E = files.find(pmd5);
\tif (!E) {
\t\treturn nullptr; //not found
\t}
\tif (E->get().offset == 0) {
\t\treturn nullptr; //was erased
\t}

\treturn E->get().src->get_file(p_path, &E->get());
}

bool PackedData::has_path(const String &p_path) {
\treturn files.has(PathMD5(p_path.md5_buffer()));
}""",
        """FileAccess *PackedData::try_open_path(const String &p_path) {
\tString norm = p_path.find("\\\\") != -1 ? p_path.replace("\\\\", "/") : p_path;
\tPathMD5 pmd5(norm.md5_buffer());
\tMap<PathMD5, PackedFile>::Element *E = files.find(pmd5);
\tif (E) {
\t\tif (E->get().offset == 0) {
\t\t\treturn nullptr; //was erased
\t\t}
\t\treturn E->get().src->get_file(norm, &E->get());
\t}
\t// Brotato-iOS: case-insensitive fallback for Windows-authored PC mods on APFS
\tPathMD5 lmd5(norm.to_lower().md5_buffer());
\tMap<PathMD5, PackedFile>::Element *LE = files_lower.find(lmd5);
\tif (!LE || LE->get().offset == 0) {
\t\treturn nullptr;
\t}
\tconst String &resolved = LE->get().orig_path.empty() ? norm : LE->get().orig_path;
\treturn LE->get().src->get_file(resolved, &LE->get());
}

bool PackedData::has_path(const String &p_path) {
\tString norm = p_path.find("\\\\") != -1 ? p_path.replace("\\\\", "/") : p_path;
\tif (files.has(PathMD5(norm.md5_buffer()))) {
\t\treturn true;
\t}
\treturn files_lower.has(PathMD5(norm.to_lower().md5_buffer()));
}""",
        "file_access_pack.h: case-insensitive & backslash-normalized lookup",
    )

    replace_once(
        cpp,
        """void PackedData::add_path(const String &p_pkg_path, const String &p_path, uint64_t p_ofs, uint64_t p_size, const uint8_t *p_md5, PackSource *p_src, bool p_replace_files) {
\tPathMD5 pmd5(p_path.md5_buffer());

\tbool exists = files.has(pmd5);

\tPackedFile pf;
\tpf.pack = p_pkg_path;
\tpf.offset = p_ofs;
\tpf.size = p_size;
\tfor (int i = 0; i < 16; i++) {
\t\tpf.md5[i] = p_md5[i];
\t}
\tpf.src = p_src;

\tif (!exists || p_replace_files) {
\t\tfiles[pmd5] = pf;
\t}""",
        """void PackedData::add_path(const String &p_pkg_path, const String &p_path, uint64_t p_ofs, uint64_t p_size, const uint8_t *p_md5, PackSource *p_src, bool p_replace_files) {
\tString norm_path = p_path.find("\\\\") != -1 ? p_path.replace("\\\\", "/") : p_path;
\tPathMD5 pmd5(norm_path.md5_buffer());
\tPathMD5 lmd5(norm_path.to_lower().md5_buffer());

\tbool exists = files.has(pmd5);

\tPackedFile pf;
\tpf.pack = p_pkg_path;
\tpf.orig_path = norm_path;
\tpf.offset = p_ofs;
\tpf.size = p_size;
\tfor (int i = 0; i < 16; i++) {
\t\tpf.md5[i] = p_md5[i];
\t}
\tpf.src = p_src;

\tif (!exists || p_replace_files) {
\t\tfiles[pmd5] = pf;
\t\tfiles_lower[lmd5] = pf;
\t}""",
        "file_access_pack.cpp: populate files_lower on add_path",
    )


def patch_engine_fps(godot_root: Path) -> None:
    p = godot_root / "core" / "engine.cpp"
    replace_once(
        p,
        """void Engine::set_target_fps(int p_fps) {
\t_target_fps = p_fps > 0 ? p_fps : 0;
}""",
        """int g_brotato_fps_override = 0;

void Engine::set_target_fps(int p_fps) {
\tif (g_brotato_fps_override >= 120) {
\t\t// ProMotion 120Hz paced directly by CADisplayLink; ignore Brotato's 60 FPS cap.
\t\t_target_fps = 0;
\t\treturn;
\t}
\tif (g_brotato_fps_override == 60) {
\t\t// 60Hz mode paced cleanly by 60Hz CADisplayLink.
\t\t_target_fps = 0;
\t\treturn;
\t}
\t_target_fps = p_fps > 0 ? p_fps : 0;
}""",
        "engine.cpp: respect iOS 60/120 FPS override",
    )


def patch_ios_platform(godot_root: Path) -> None:
    # 1. godot_view.h
    gvh = godot_root / "platform" / "iphone" / "godot_view.h"
    replace_once(
        gvh,
        """- (void)stopRendering;
- (void)startRendering;""",
        """- (void)stopRendering;
- (void)startRendering;
- (void)brotatoSetPreferredFPS:(int)fps;""",
        "godot_view.h: declare brotatoSetPreferredFPS",
    )

    # 2. godot_view.mm
    gvm = godot_root / "platform" / "iphone" / "godot_view.mm"
    replace_once(
        gvm,
        """@implementation GodotView""",
        """static __weak GodotView *g_brotato_active_godot_view = nil;
static int g_brotato_requested_fps = 60;

extern "C" __attribute__((visibility("default"))) void brotato_godot_view_set_fps(int fps) {
\tint clamped = (fps >= 90) ? 120 : 60;
\tg_brotato_requested_fps = clamped;
\tdispatch_async(dispatch_get_main_queue(), ^{
\t\tGodotView *v = g_brotato_active_godot_view;
\t\tif (v) {
\t\t\t[v brotatoSetPreferredFPS:clamped];
\t\t}
\t});
}

@implementation GodotView""",
        "godot_view.mm: add brotato_godot_view_set_fps hook",
    )

    replace_once(
        gvm,
        """- (void)startRendering {
\tif (self.isActive) {
\t\treturn;
\t}

\tself.isActive = YES;

\tprintf("start animation!\\n");

\tif (self.useCADisplayLink) {
\t\tself.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(drawView)];

\t\tif (GLOBAL_GET("display/window/ios/allow_high_refresh_rate")) {
\t\t\tself.displayLink.preferredFramesPerSecond = 120;
\t\t} else {
\t\t\tself.displayLink.preferredFramesPerSecond = 60;
\t\t}

\t\t// Setup DisplayLink in main thread
\t\t[self.displayLink addToRunLoop:[NSRunLoop currentRunLoop] forMode:NSRunLoopCommonModes];
\t}""",
        """- (void)brotatoApplyDisplayLinkFPS:(int)fps {
\tif (!self.displayLink) {
\t\treturn;
\t}
\tint clamped = (fps >= 90) ? 120 : 60;
\tif (@available(iOS 15.0, *)) {
\t\tif (clamped >= 120) {
\t\t\tself.displayLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
\t\t} else {
\t\t\tself.displayLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 60, 60);
\t\t}
\t}
\tself.displayLink.preferredFramesPerSecond = clamped;
}

- (void)brotatoSetPreferredFPS:(int)fps {
\tg_brotato_requested_fps = (fps >= 90) ? 120 : 60;
\t[self brotatoApplyDisplayLinkFPS:g_brotato_requested_fps];
}

- (void)startRendering {
\tg_brotato_active_godot_view = self;
\tif (self.isActive) {
\t\treturn;
\t}

\tself.isActive = YES;

\tprintf("start animation!\\n");

\tif (self.useCADisplayLink) {
\t\tself.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(drawView)];
\t\t[self brotatoApplyDisplayLinkFPS:g_brotato_requested_fps];

\t\t// Setup DisplayLink in main thread
\t\t[self.displayLink addToRunLoop:[NSRunLoop currentRunLoop] forMode:NSRunLoopCommonModes];
\t}""",
        "godot_view.mm: 60/120Hz ProMotion CAFrameRateRange support",
    )

    # 3. godot_view_renderer.mm
    gvrm = godot_root / "platform" / "iphone" / "godot_view_renderer.mm"
    replace_once(
        gvrm,
        """- (void)renderOnView:(UIView *)view {
\tif (!OSIPhone::get_singleton()) {
\t\treturn;
\t}

\tOSIPhone::get_singleton()->iterate();
}""",
        """extern "C" void brotato_bridge_on_frame_tick(void);

- (void)renderOnView:(UIView *)view {
\tif (!OSIPhone::get_singleton()) {
\t\treturn;
\t}

\tbrotato_bridge_on_frame_tick();
\tOSIPhone::get_singleton()->iterate();
}""",
        "godot_view_renderer.mm: hook brotato_bridge_on_frame_tick",
    )

    # 4. view_controller.mm
    vcm = godot_root / "platform" / "iphone" / "view_controller.mm"
    replace_once(
        vcm,
        """- (BOOL)godotViewFinishedSetup:(GodotView *)view {
\t[self.godotLoadingOverlay removeFromSuperview];
\tself.godotLoadingOverlay = nil;

\treturn YES;
}""",
        """extern "C" void brotato_native_attach_overlay(UIViewController *vc, UIView *godotView);
extern "C" void brotato_native_request_landscape(UIViewController *vc);

- (void)viewDidAppear:(BOOL)animated {
\t[super viewDidAppear:animated];
\tbrotato_native_request_landscape(self);
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
\t[super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
\t[coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> ctx) {
\t\t(void)ctx;
\t\t[self.godotView setNeedsLayout];
\t\t[self.godotView layoutIfNeeded];
\t} completion:^(id<UIViewControllerTransitionCoordinatorContext> ctx) {
\t\t(void)ctx;
\t\t[self.godotView setNeedsLayout];
\t\t[self.godotView layoutIfNeeded];
\t}];
}

- (BOOL)godotViewFinishedSetup:(GodotView *)view {
\t[self.godotLoadingOverlay removeFromSuperview];
\tself.godotLoadingOverlay = nil;
\tstatic BOOL s_overlay_attached = NO;
\tif (!s_overlay_attached) {
\t\ts_overlay_attached = YES;
\t\tbrotato_native_attach_overlay(self, view);
\t\tbrotato_native_request_landscape(self);
\t}

\treturn YES;
}""",
        "view_controller.mm: attach SwiftUI overlay & enforce landscape rotation",
    )

    replace_once(
        vcm,
        """- (BOOL)shouldAutorotate {
\tif (!OSIPhone::get_singleton()) {
\t\treturn NO;
\t}

\tswitch (OS::get_singleton()->get_screen_orientation()) {
\t\tcase OS::SCREEN_SENSOR:
\t\tcase OS::SCREEN_SENSOR_LANDSCAPE:
\t\tcase OS::SCREEN_SENSOR_PORTRAIT:
\t\t\treturn YES;
\t\tdefault:
\t\t\treturn NO;
\t}
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
\tif (!OSIPhone::get_singleton()) {
\t\treturn UIInterfaceOrientationMaskAll;
\t}

\tswitch (OS::get_singleton()->get_screen_orientation()) {
\t\tcase OS::SCREEN_PORTRAIT:
\t\t\treturn UIInterfaceOrientationMaskPortrait;
\t\tcase OS::SCREEN_REVERSE_LANDSCAPE:
\t\t\treturn UIInterfaceOrientationMaskLandscapeRight;
\t\tcase OS::SCREEN_REVERSE_PORTRAIT:
\t\t\treturn UIInterfaceOrientationMaskPortraitUpsideDown;
\t\tcase OS::SCREEN_SENSOR_LANDSCAPE:
\t\t\treturn UIInterfaceOrientationMaskLandscape;
\t\tcase OS::SCREEN_SENSOR_PORTRAIT:
\t\t\treturn UIInterfaceOrientationMaskPortrait | UIInterfaceOrientationMaskPortraitUpsideDown;
\t\tcase OS::SCREEN_SENSOR:
\t\t\treturn UIInterfaceOrientationMaskAll;
\t\tcase OS::SCREEN_LANDSCAPE:
\t\t\treturn UIInterfaceOrientationMaskLandscapeLeft;
\t}
}""",
        """- (BOOL)shouldAutorotate {
\treturn YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
\treturn UIInterfaceOrientationMaskLandscape;
}

- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation {
\treturn UIInterfaceOrientationLandscapeRight;
}""",
        "view_controller.mm: unlock full LandscapeLeft/LandscapeRight autorotation",
    )

    # 5. app_delegate.mm: LiveContainer fallback if UIScene manifest isn't used
    adm = godot_root / "platform" / "iphone" / "app_delegate.mm"
    replace_once(
        adm,
        """\tbool keep_screen_on = bool(GLOBAL_DEF("display/window/energy_saving/keep_screen_on", true));
\tOSIPhone::get_singleton()->set_keep_screen_on(keep_screen_on);

\treturn TRUE;""",
        """\tbool keep_screen_on = bool(GLOBAL_DEF("display/window/energy_saving/keep_screen_on", true));
\tOSIPhone::get_singleton()->set_keep_screen_on(keep_screen_on);

\t// Brotato-iOS: LiveContainer / classic single-window fallback when UIApplicationSceneManifest is absent
\tNSDictionary *sceneManifest = [[[NSBundle mainBundle] infoDictionary] objectForKey:@"UIApplicationSceneManifest"];
\tif (!sceneManifest && !self.window) {
\t\tUIWindowScene *activeScene = nil;
\t\tfor (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
\t\t\tif ([s isKindOfClass:[UIWindowScene class]]) {
\t\t\t\tUIWindowScene *ws = (UIWindowScene *)s;
\t\t\t\tif (!activeScene || ws.activationState == UISceneActivationStateForegroundActive) {
\t\t\t\t\tactiveScene = ws;
\t\t\t\t}
\t\t\t}
\t\t}
\t\tif (activeScene) {
\t\t\tself.window = [[UIWindow alloc] initWithWindowScene:activeScene];
\t\t} else {
\t\t\tself.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
\t\t}
\t\t[self createViewController];
\t}

\treturn TRUE;""",
        "app_delegate.mm: LiveContainer UIWindowScene-aware fallback",
    )

    # 6. godot_iphone.mm: pre-boot AutoCompat, Brotato.pck resolution, --mods-path / --configs-path, iOS settings
    gim = godot_root / "platform" / "iphone" / "godot_iphone.mm"
    replace_once(
        gim,
        """#include "core/ustring.h"
#include "main/main.h"
#include "os_iphone.h"

#include <stdio.h>
#include <string.h>
#include <unistd.h>""",
        """#include "core/project_settings.h"
#include "core/ustring.h"
#include "main/main.h"
#include "os_iphone.h"

#include <stdio.h>
#include <string.h>
#include <unistd.h>

extern "C" {
void brotato_native_preboot_prepare(const char *documents_dir_utf8, char *active_mods_dir_out, int active_mods_dir_len, char *configs_dir_out, int configs_dir_len);
void brotato_native_get_initial_display_prefs(int *fps_out, int *physics_interp_out, int *fullscreen_expand_out);
int brotato_native_get_initial_avoid_safe_area(void);
}
extern int g_brotato_avoid_safe_area;""",
        "godot_iphone.mm: include ProjectSettings & native preboot declarations",
    )

    replace_once(
        gim,
        """\tchar *fargv[64];
\tfor (int i = 0; i < argc; i++) {
\t\tfargv[i] = argv[i];
\t}
\tfargv[argc] = NULL;
\targc = add_path(argc, fargv);
\targc = add_cmdline(argc, fargv);

\tprintf("os created\\n");
\tError err = Main::setup(fargv[0], argc - 1, &fargv[1], false);
\tprintf("setup %i\\n", err);""",
        """\t// Brotato-iOS: run AutoCompat, CrashSentinel & LCModHub sync BEFORE Godot boots
\tstatic char s_active_mods_arg[1024] = { 0 };
\tstatic char s_configs_arg[1024] = { 0 };
\tstatic char s_pck_path[1024] = { 0 };
\tchar active_mods_buf[960] = { 0 };
\tchar configs_buf[960] = { 0 };
\tCharString docs_utf8 = data_dir.utf8();
\tbrotato_native_preboot_prepare(docs_utf8.get_data(), active_mods_buf, sizeof(active_mods_buf), configs_buf, sizeof(configs_buf));

\t// Prefer external Documents/Brotato.pck if user updated game data, else bundled Brotato.pck
\tNSString *docsNS = [NSString stringWithUTF8String:docs_utf8.get_data()];
\tNSString *extPck = [docsNS stringByAppendingPathComponent:@"Brotato.pck"];
\tNSString *bundlePck = [[NSBundle mainBundle] pathForResource:@"Brotato" ofType:@"pck"];
\tNSString *chosenPck = [[NSFileManager defaultManager] fileExistsAtPath:extPck] ? extPck : bundlePck;
\tif (chosenPck.length > 0) {
\t\tstrncpy(s_pck_path, [chosenPck UTF8String], sizeof(s_pck_path) - 1);
\t}

\tchar *fargv[64];
\tint max_in = argc < 48 ? argc : 48;
\tfor (int i = 0; i < max_in; i++) {
\t\tfargv[i] = argv[i];
\t}
\targc = max_in;
\tfargv[argc] = NULL;
\targc = add_path(argc, fargv);
\targc = add_cmdline(argc, fargv);

\tif (s_pck_path[0] != 0 && argc + 2 < 63) {
\t\tfargv[argc++] = (char *)"--main-pack";
\t\tfargv[argc++] = s_pck_path;
\t}
\tif (active_mods_buf[0] != 0 && argc + 1 < 63) {
\t\tsnprintf(s_active_mods_arg, sizeof(s_active_mods_arg), "--mods-path=%s", active_mods_buf);
\t\tfargv[argc++] = s_active_mods_arg;
\t}
\tif (configs_buf[0] != 0 && argc + 1 < 63) {
\t\tsnprintf(s_configs_arg, sizeof(s_configs_arg), "--configs-path=%s", configs_buf);
\t\tfargv[argc++] = s_configs_arg;
\t}
\tfargv[argc] = NULL;

\tprintf("os created (pck=%s)\\n", s_pck_path);
\tError err = Main::setup(fargv[0], argc - 1, &fargv[1], false);
\tprintf("setup %i\\n", err);

\tif (err == OK && ProjectSettings::get_singleton()) {
\t\tProjectSettings *ps = ProjectSettings::get_singleton();
\t\tps->set("input_devices/pointing/emulate_mouse_from_touch", true);
\t\tps->set("logging/file_logging/enable_file_logging", true);
\t\tps->set("logging/file_logging/log_path", "user://logs/godot.log");
\t\tps->set("display/window/ios/allow_high_refresh_rate", true);
\t\tps->set("display/window/ios/hide_status_bar", true);
\t\tps->set("display/window/ios/hide_home_indicator", true);
\t\tps->set("display/window/ios/suppress_ui_gesture", true);
\t\tps->set("display/window/handheld/orientation", "sensor_landscape");
\t\tps->set("rendering/environment/default_clear_color", Color(0.0f, 0.0f, 0.0f, 1.0f));
\t\tif (OS::get_singleton()) {
\t\t\tOS::get_singleton()->set_screen_orientation(OS::SCREEN_SENSOR_LANDSCAPE);
\t\t}
\t\tint init_fps = 60, init_interp = 1, init_stretch = 0;
\t\tbrotato_native_get_initial_display_prefs(&init_fps, &init_interp, &init_stretch);
\t\tg_brotato_avoid_safe_area = brotato_native_get_initial_avoid_safe_area() ? 1 : 0;
\t\tconst char *aspect_str = (init_stretch == 1) ? "keep" : ((init_stretch == 2) ? "expand" : "ignore");
\t\tps->set("display/window/stretch/aspect", aspect_str);
\t}""",
        "godot_iphone.mm: inject preboot AutoCompat, main-pack, mods-path, and iOS settings",
    )


def patch_scene_tree_safe_area(godot_root: Path) -> None:
    """Inset root viewport horizontally by iOS safeAreaInsets (Dynamic Island / Notch) when enabled."""
    st = godot_root / "scene" / "main" / "scene_tree.cpp"
    replace_once(
        st,
        """void SceneTree::_update_root_rect() {
\tif (stretch_mode == STRETCH_MODE_DISABLED) {
\t\t_update_font_oversampling(stretch_scale);
\t\troot->set_size(last_screen_size.floor());
\t\troot->set_attach_to_screen_rect(Rect2(Point2(), last_screen_size));
\t\troot->set_size_override_stretch(true);
\t\troot->set_size_override(true, (last_screen_size / stretch_scale).floor());
\t\troot->update_canvas_items();
\t\treturn; //user will take care
\t}

\t//actual screen video mode
\tSize2 video_mode = OS::get_singleton()->get_window_size();
\tSize2 desired_res = stretch_min;""",
        """int g_brotato_avoid_safe_area = 1;
extern "C" void brotato_native_get_horizontal_safe_insets_px(float *left_px_out, float *right_px_out);

void SceneTree::_update_root_rect() {
\tif (stretch_mode == STRETCH_MODE_DISABLED) {
\t\t_update_font_oversampling(stretch_scale);
\t\troot->set_size(last_screen_size.floor());
\t\troot->set_attach_to_screen_rect(Rect2(Point2(), last_screen_size));
\t\troot->set_size_override_stretch(true);
\t\troot->set_size_override(true, (last_screen_size / stretch_scale).floor());
\t\troot->update_canvas_items();
\t\treturn; //user will take care
\t}

\t//actual screen video mode (inset horizontally for Dynamic Island / Notch when enabled)
\tSize2 raw_video_mode = OS::get_singleton()->get_window_size();
\tfloat safe_l = 0.0f;
\tfloat safe_r = 0.0f;
\tif (g_brotato_avoid_safe_area && raw_video_mode.x > raw_video_mode.y) {
\t\tbrotato_native_get_horizontal_safe_insets_px(&safe_l, &safe_r);
\t\tif (safe_l < 0.0f) {
\t\t\tsafe_l = 0.0f;
\t\t}
\t\tif (safe_r < 0.0f) {
\t\t\tsafe_r = 0.0f;
\t\t}
\t\tif (safe_l + safe_r > raw_video_mode.x * 0.45f) {
\t\t\tsafe_l = 0.0f;
\t\t\tsafe_r = 0.0f;
\t\t}
\t\tsafe_l = Math::round(safe_l);
\t\tsafe_r = Math::round(safe_r);
\t}
\tSize2 video_mode(MAX(1.0f, raw_video_mode.x - safe_l - safe_r), raw_video_mode.y);
\tSize2 desired_res = stretch_min;""",
        "scene_tree.cpp: compute usable landscape rect avoiding Dynamic Island / Notch safe area",
    )

    replace_once(
        st,
        """\tSize2 margin;
\tSize2 offset;
\t//black bars and margin
\tif (stretch_aspect != STRETCH_ASPECT_EXPAND && screen_size.x < video_mode.x) {
\t\tmargin.x = Math::round((video_mode.x - screen_size.x) / 2.0);
\t\tVisualServer::get_singleton()->black_bars_set_margins(margin.x, 0, margin.x, 0);
\t\toffset.x = Math::round(margin.x * viewport_size.y / screen_size.y);
\t} else if (stretch_aspect != STRETCH_ASPECT_EXPAND && screen_size.y < video_mode.y) {
\t\tmargin.y = Math::round((video_mode.y - screen_size.y) / 2.0);
\t\tVisualServer::get_singleton()->black_bars_set_margins(0, margin.y, 0, margin.y);
\t\toffset.y = Math::round(margin.y * viewport_size.x / screen_size.x);
\t} else {
\t\tVisualServer::get_singleton()->black_bars_set_margins(0, 0, 0, 0);
\t}""",
        """\tSize2 margin(safe_l, 0);
\tfloat margin_r = safe_r;
\tfloat margin_b = 0;
\t//black bars and margin (includes safe-area insets + optional aspect letterbox)
\tif (stretch_aspect != STRETCH_ASPECT_EXPAND && screen_size.x < video_mode.x) {
\t\tfloat extra_x = Math::round((video_mode.x - screen_size.x) / 2.0);
\t\tmargin.x = safe_l + extra_x;
\t\tmargin_r = MAX(0.0f, raw_video_mode.x - screen_size.x - margin.x);
\t} else if (stretch_aspect != STRETCH_ASPECT_EXPAND && screen_size.y < video_mode.y) {
\t\tmargin.y = Math::round((video_mode.y - screen_size.y) / 2.0);
\t\tmargin_b = MAX(0.0f, raw_video_mode.y - screen_size.y - margin.y);
\t}
\tVisualServer::get_singleton()->black_bars_set_margins(
\t\t\t(int)Math::round(margin.x),
\t\t\t(int)Math::round(margin.y),
\t\t\t(int)Math::round(margin_r),
\t\t\t(int)Math::round(margin_b));""",
        "scene_tree.cpp: apply safe-area + aspect black bar margins cleanly",
    )


def main() -> int:
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <path-to-godot-3.x-source>")
        return 2
    godot_root = Path(sys.argv[1]).resolve()
    patches_root = Path(__file__).resolve().parent

    print(f"Applying Brotato-iOS patches to Godot 3.x tree: {godot_root}")
    copy_modules(patches_root, godot_root)
    patch_project_settings(godot_root)
    patch_file_access_pack(godot_root)
    patch_engine_fps(godot_root)
    patch_scene_tree_safe_area(godot_root)
    patch_ios_platform(godot_root)
    print("All Brotato-iOS Godot 3.x patches applied cleanly!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
