#import "GameData.h"

NSURL *TDMGameDirectory(NSError **error) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *documents = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *root = [documents URLByAppendingPathComponent:@"darkmod" isDirectory:YES];
    return [fm createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:error] ? root : nil;
}

BOOL TDMHasGameData(NSURL *root) {
    if (!root || [NSFileManager.defaultManager fileExistsAtPath:[[root URLByAppendingPathComponent:@".importing"] path]]) return NO;
    for (NSString *name in @[@"tdm_base01.pk4", @"tdm_gui01.pk4", @"tdm_player01.pk4"]) {
        NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:
            [[root URLByAppendingPathComponent:name] path] error:nil];
        if (![attributes[NSFileType] isEqual:NSFileTypeRegular] || [attributes[NSFileSize] unsignedLongLongValue] < 22) return NO;
    }
    return YES;
}

// Import only distribution assets. Saved games, preferences and the active mission stay with the guest.
BOOL TDMImportGameFolder(NSURL *source, NSError **error) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *destination = TDMGameDirectory(error);
    if (!destination) return NO;
    BOOL scoped = [source startAccessingSecurityScopedResource];
    @try {
        if (!TDMHasGameData(source)) {
            if (error) *error = [NSError errorWithDomain:@"TheDarkMod.Import" code:1 userInfo:
                @{NSLocalizedDescriptionKey: @"Choose the installation folder containing the tdm_*.pk4 files."}];
            return NO;
        }
        if ([source.URLByResolvingSymlinksInPath.path isEqual:destination.URLByResolvingSymlinksInPath.path]) return YES;
        NSURL *marker = [destination URLByAppendingPathComponent:@".importing"];
        if (![[NSData data] writeToURL:marker options:NSDataWritingAtomic error:error]) return NO;
        __block NSError *failure = nil;
        NSArray *keys = @[NSURLIsDirectoryKey, NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey];
        NSDirectoryEnumerator *files = [fm enumeratorAtURL:source includingPropertiesForKeys:keys
            options:NSDirectoryEnumerationSkipsHiddenFiles errorHandler:^BOOL(NSURL *url, NSError *issue) {
                failure = issue; return NO;
            }];
        for (NSURL *file in files) {
            NSDictionary *values = [file resourceValuesForKeys:keys error:&failure];
            if (!values) break;
            if ([values[NSURLIsSymbolicLinkKey] boolValue]) { [files skipDescendants]; continue; }
            NSString *rel = [file.path substringFromIndex:source.path.length];
            NSArray *parts = [[rel stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]] pathComponents];
            BOOL mission = [parts.firstObject isEqual:@"fms"];
            if ([values[NSURLIsDirectoryKey] boolValue]) {
                if (!mission || parts.count > 2) [files skipDescendants];
                continue;
            }
            NSString *name = parts.lastObject;
            BOOL core = parts.count == 1 && [name hasPrefix:@"tdm_"];
            if (![values[NSURLIsRegularFileKey] boolValue] || ![name.pathExtension.lowercaseString isEqual:@"pk4"] ||
                !(core || (mission && (parts.count==2 || parts.count==3)))) continue;
            NSURL *out = destination;
            for (NSString *part in parts) out = [out URLByAppendingPathComponent:part];
            if (![fm createDirectoryAtURL:out.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&failure]) break;
            NSURL *tmp = [out.URLByDeletingLastPathComponent URLByAppendingPathComponent:
                [@".import-" stringByAppendingString:NSUUID.UUID.UUIDString]];
            if (![fm copyItemAtURL:file toURL:tmp error:&failure]) { [fm removeItemAtURL:tmp error:nil]; break; }
            BOOL ok = [fm fileExistsAtPath:out.path] ? [fm replaceItemAtURL:out withItemAtURL:tmp backupItemName:nil options:0 resultingItemURL:nil error:&failure]
                                                     : [fm moveItemAtURL:tmp toURL:out error:&failure];
            if (!ok) { [fm removeItemAtURL:tmp error:nil]; break; }
        }
        if (failure) {
            if (error) *error = failure;
            return NO;
        }
        return [fm removeItemAtURL:marker error:error] && TDMHasGameData(destination);
    } @finally {
        if (scoped) [source stopAccessingSecurityScopedResource];
    }
}
