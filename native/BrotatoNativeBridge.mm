#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <mach/mach.h>
#import <objc/runtime.h>
#import <os/proc.h>
#import "BrotatoNativeBridge.h"
#import "BrotatoSwift-Swift.h"

// Godot 3.x iOS template plugin hooks (no external iOS .xcframework Godot plugins used)
void godot_ios_plugins_initialize() {}
void godot_ios_plugins_deinitialize() {}

// ---- Landscape Autorotation Enforcement (iOS 16+ & LiveContainer-3.8.14-Ultimate) ----

static Class g_brotato_hooked_delegate_cls = Nil;
static BOOL g_brotato_orientation_observers_installed = NO;
static __weak UIViewController *g_brotato_root_vc = nil;
static __weak UIView *g_brotato_godot_view = nil;

static UIInterfaceOrientationMask brotato_app_supported_orientations_imp(
    id self, SEL _cmd, UIApplication *application, UIWindow *window)
{
    (void)self; (void)_cmd; (void)application; (void)window;
    return UIInterfaceOrientationMaskLandscape;
}

static void brotato_install_landscape_delegate_hook(void) {
    id<UIApplicationDelegate> delegate = [UIApplication sharedApplication].delegate;
    if (!delegate) return;
    Class cls = object_getClass(delegate);
    if (!cls || cls == g_brotato_hooked_delegate_cls) return;
    SEL sel = @selector(application:supportedInterfaceOrientationsForWindow:);
    char types[32];
    snprintf(types, sizeof(types), "%s@:@@", @encode(UIInterfaceOrientationMask));
    class_replaceMethod(cls, sel, (IMP)brotato_app_supported_orientations_imp, types);
    g_brotato_hooked_delegate_cls = cls;
}

static UIWindowScene *brotato_ensure_window_scene(UIWindow *uiWin) {
    if (uiWin && uiWin.windowScene) return uiWin.windowScene;
    UIWindowScene *best = nil;
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)s;
        if (!best || ws.activationState == UISceneActivationStateForegroundActive) {
            best = ws;
            if (ws.activationState == UISceneActivationStateForegroundActive) break;
        }
    }
    if (uiWin && !uiWin.windowScene && best) {
        uiWin.windowScene = best;
    }
    return best;
}

static void brotato_sync_window_bounds_and_layout(UIViewController *vc) {
    if (!vc) return;
    UIWindow *win = vc.view.window;
    UIWindowScene *scene = brotato_ensure_window_scene(win);
    if (win && scene) {
        CGRect sb = scene.coordinateSpace.bounds;
        if (sb.size.width > 0 && sb.size.height > 0 && !CGRectEqualToRect(win.frame, sb)) {
            win.frame = sb;
            [win layoutIfNeeded];
        }
    }
    [vc.view setNeedsLayout];
    [vc.view layoutIfNeeded];
}

static void brotato_perform_landscape_request(UIViewController *vc, BOOL escalateIfPortrait) {
    if (!vc) return;
    g_brotato_root_vc = vc;
    brotato_install_landscape_delegate_hook();

    if (!g_brotato_orientation_observers_installed) {
        g_brotato_orientation_observers_installed = YES;
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserverForName:UISceneDidActivateNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
            (void)note;
            UIViewController *rvc = g_brotato_root_vc;
            if (rvc) brotato_perform_landscape_request(rvc, YES);
        }];
        [nc addObserverForName:UIDeviceOrientationDidChangeNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
            (void)note;
            UIViewController *rvc = g_brotato_root_vc;
            if (!rvc) return;
            UIDeviceOrientation dev = [UIDevice currentDevice].orientation;
            if (dev == UIDeviceOrientationLandscapeLeft || dev == UIDeviceOrientationLandscapeRight) {
                if (@available(iOS 16.0, *)) {
                    [rvc setNeedsUpdateOfSupportedInterfaceOrientations];
                }
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    brotato_sync_window_bounds_and_layout(rvc);
                });
            }
        }];
    }

    UIWindow *win = vc.view.window;
    UIWindowScene *scene = brotato_ensure_window_scene(win);

    if (@available(iOS 16.0, *)) {
        [vc setNeedsUpdateOfSupportedInterfaceOrientations];
    }

    BOOL sceneLandscape = (scene != nil) && UIInterfaceOrientationIsLandscape(scene.interfaceOrientation);
    BOOL winLandscape = (win != nil) && (win.bounds.size.width > win.bounds.size.height);
    if (sceneLandscape && (!win || winLandscape)) {
        brotato_sync_window_bounds_and_layout(vc);
        return;
    }

    if (@available(iOS 16.0, *)) {
        if (scene) {
            UIInterfaceOrientationMask mask = escalateIfPortrait
                ? UIInterfaceOrientationMaskLandscapeRight
                : UIInterfaceOrientationMaskLandscape;
            UIWindowSceneGeometryPreferencesIOS *prefs =
                [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:mask];
            [scene requestGeometryUpdateWithPreferences:prefs errorHandler:^(NSError *error) {
                (void)error;
            }];

            // After rotating out of portrait, immediately re-open both landscape sides (Left <-> Right)
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIViewController *rvc = g_brotato_root_vc;
                if (!rvc) return;
                UIWindow *w2 = rvc.view.window;
                UIWindowScene *s2 = brotato_ensure_window_scene(w2);
                BOOL stillPortrait = s2 && !UIInterfaceOrientationIsLandscape(s2.interfaceOrientation);
                if (stillPortrait && !escalateIfPortrait) {
                    brotato_perform_landscape_request(rvc, YES);
                } else {
                    if (escalateIfPortrait && s2 && UIInterfaceOrientationIsLandscape(s2.interfaceOrientation)) {
                        // Unlock both LandscapeLeft <-> LandscapeRight after escaping portrait lock
                        if (@available(iOS 16.0, *)) {
                            UIWindowSceneGeometryPreferencesIOS *bothLandscape =
                                [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskLandscape];
                            [s2 requestGeometryUpdateWithPreferences:bothLandscape errorHandler:nil];
                        }
                    }
                    if (@available(iOS 16.0, *)) {
                        [rvc setNeedsUpdateOfSupportedInterfaceOrientations];
                    }
                    brotato_sync_window_bounds_and_layout(rvc);
                }
            });
        }
    }
}

extern "C" {

void brotato_native_request_landscape(UIViewController *vc) {
    @autoreleasepool {
        dispatch_async(dispatch_get_main_queue(), ^{
            brotato_perform_landscape_request(vc, NO);
        });
    }
}

void brotato_native_preboot_prepare(const char *documents_dir_utf8,
                                    char *active_mods_dir_out,
                                    int active_mods_dir_len,
                                    char *configs_dir_out,
                                    int configs_dir_len) {
    @autoreleasepool {
        NSString *docsPath = documents_dir_utf8 ? [NSString stringWithUTF8String:documents_dir_utf8] : @"";
        if (docsPath.length == 0) {
            NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
            docsPath = paths.firstObject ?: @"";
        }
        NSDictionary<NSString *, NSString *> *dirs = [BrotatoSwiftEntry prebootPrepareWithDocumentsPath:docsPath];
        NSString *activeMods = dirs[@"activeModsDir"] ?: @"";
        NSString *configsDir = dirs[@"configsDir"] ?: @"";

        if (active_mods_dir_out && active_mods_dir_len > 0) {
            strncpy(active_mods_dir_out, [activeMods UTF8String], (size_t)active_mods_dir_len - 1);
            active_mods_dir_out[active_mods_dir_len - 1] = '\0';
        }
        if (configs_dir_out && configs_dir_len > 0) {
            strncpy(configs_dir_out, [configsDir UTF8String], (size_t)configs_dir_len - 1);
            configs_dir_out[configs_dir_len - 1] = '\0';
        }
    }
}

void brotato_native_attach_overlay(UIViewController *vc, UIView *godotView) {
    @autoreleasepool {
        g_brotato_root_vc = vc;
        g_brotato_godot_view = godotView;
        dispatch_async(dispatch_get_main_queue(), ^{
            g_brotato_root_vc = vc;
            g_brotato_godot_view = godotView;
            [BrotatoSwiftEntry attachOverlayToViewController:vc godotView:godotView];
        });
    }
}

void brotato_native_apply_display_fps(int fps) {
    brotato_godot_view_set_fps(fps);
}

void brotato_native_mark_boot_healthy(void) {
    @autoreleasepool {
        [BrotatoSwiftEntry markBootHealthy];
    }
}

void brotato_native_open_mod_manager(void) {
    @autoreleasepool {
        dispatch_async(dispatch_get_main_queue(), ^{
            [BrotatoSwiftEntry openModManager];
        });
    }
}

void brotato_native_open_workshop(const char *url_utf8) {
    @autoreleasepool {
        NSString *url = url_utf8 ? [NSString stringWithUTF8String:url_utf8] : @"";
        dispatch_async(dispatch_get_main_queue(), ^{
            [BrotatoSwiftEntry openWorkshopWithUrl:url];
        });
    }
}

void brotato_native_get_initial_display_prefs(int *fps_out, int *physics_interp_out, int *stretch_mode_out) {
    @autoreleasepool {
        NSDictionary<NSString *, NSNumber *> *prefs = [BrotatoSwiftEntry initialDisplayPrefs];
        if (fps_out) *fps_out = [prefs[@"fps"] intValue] ?: 60;
        if (physics_interp_out) *physics_interp_out = [prefs[@"physicsInterp"] intValue];
        if (stretch_mode_out) *stretch_mode_out = [prefs[@"stretchMode"] intValue];
    }
}

int brotato_native_get_initial_avoid_safe_area(void) {
    @autoreleasepool {
        NSDictionary<NSString *, NSNumber *> *prefs = [BrotatoSwiftEntry initialDisplayPrefs];
        NSNumber *v = prefs[@"avoidSafeArea"];
        return v ? ([v intValue] ? 1 : 0) : 1;
    }
}

void brotato_native_get_horizontal_safe_insets_px(float *left_px_out, float *right_px_out) {
    static float s_cached_left_px = 0.0f;
    static float s_cached_right_px = 0.0f;
    if ([NSThread isMainThread]) {
        @autoreleasepool {
            CGFloat leftPt = 0.0;
            CGFloat rightPt = 0.0;
            CGFloat scale = [UIScreen mainScreen].nativeScale;
            UIView *v = g_brotato_godot_view ?: g_brotato_root_vc.view;
            if (v) {
                if (v.contentScaleFactor > 0.0) {
                    scale = v.contentScaleFactor;
                }
                UIEdgeInsets vi = v.safeAreaInsets;
                leftPt = MAX(leftPt, vi.left);
                rightPt = MAX(rightPt, vi.right);
                if (v.window) {
                    UIEdgeInsets wi = v.window.safeAreaInsets;
                    leftPt = MAX(leftPt, wi.left);
                    rightPt = MAX(rightPt, wi.right);
                }
            }
            if (leftPt <= 0.0 && rightPt <= 0.0) {
                for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
                    if ([s isKindOfClass:[UIWindowScene class]]) {
                        UIWindowScene *ws = (UIWindowScene *)s;
                        for (UIWindow *w in ws.windows) {
                            UIEdgeInsets wi = w.safeAreaInsets;
                            leftPt = MAX(leftPt, wi.left);
                            rightPt = MAX(rightPt, wi.right);
                        }
                    }
                }
            }
            // Keep Dynamic Island / Notch avoidance symmetric across left & right edges in landscape
            CGFloat symPt = MAX(leftPt, rightPt);
            s_cached_left_px = (float)(symPt * scale);
            s_cached_right_px = (float)(symPt * scale);
        }
    }
    if (left_px_out) *left_px_out = s_cached_left_px;
    if (right_px_out) *right_px_out = s_cached_right_px;
}

void brotato_native_get_dlc_flags(int *abyssal_out, int *primal_out) {
    @autoreleasepool {
        NSDictionary<NSString *, NSNumber *> *flags = [BrotatoSwiftEntry initialDlcFlags];
        if (abyssal_out) *abyssal_out = [flags[@"abyssal"] intValue];
        if (primal_out) *primal_out = [flags[@"primal"] intValue];
    }
}

void brotato_native_get_steam_identity(uint64_t *steam_id_out, char *persona_buf, int persona_buf_len) {
    @autoreleasepool {
        NSDictionary *ident = [BrotatoSwiftEntry steamIdentity];
        if (steam_id_out) {
            *steam_id_out = [ident[@"steamId"] unsignedLongLongValue];
        }
        NSString *persona = [ident[@"persona"] isKindOfClass:NSString.class] ? ident[@"persona"] : @"Brotato-iOS";
        if (persona_buf && persona_buf_len > 0) {
            strncpy(persona_buf, [persona UTF8String], (size_t)persona_buf_len - 1);
            persona_buf[persona_buf_len - 1] = '\0';
        }
    }
}

void brotato_get_memory_stats(uint64_t *footprint_bytes_out, uint64_t *available_bytes_out) {
    uint64_t footprint = 0;
    task_vm_info_data_t vmInfo;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vmInfo, &count) == KERN_SUCCESS) {
        footprint = (uint64_t)vmInfo.phys_footprint;
    }
    uint64_t avail = (uint64_t)os_proc_available_memory();
    if (footprint_bytes_out) *footprint_bytes_out = footprint;
    if (available_bytes_out) *available_bytes_out = avail;
}

} // extern "C"
