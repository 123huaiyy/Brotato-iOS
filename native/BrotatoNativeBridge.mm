#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <mach/mach.h>
#import <os/proc.h>
#import "BrotatoNativeBridge.h"
#import "BrotatoSwift-Swift.h"

// Godot 3.x iOS template plugin hooks (no external iOS .xcframework Godot plugins used)
void godot_ios_plugins_initialize() {}
void godot_ios_plugins_deinitialize() {}

extern "C" {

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
        dispatch_async(dispatch_get_main_queue(), ^{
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

void brotato_native_get_initial_display_prefs(int *fps_out, int *physics_interp_out, int *fullscreen_expand_out) {
    @autoreleasepool {
        NSDictionary<NSString *, NSNumber *> *prefs = [BrotatoSwiftEntry initialDisplayPrefs];
        if (fps_out) *fps_out = [prefs[@"fps"] intValue] ?: 60;
        if (physics_interp_out) *physics_interp_out = [prefs[@"physicsInterp"] intValue];
        if (fullscreen_expand_out) *fullscreen_expand_out = [prefs[@"fullscreenExpand"] intValue];
    }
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
