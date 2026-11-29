#import <Foundation/Foundation.h>

// Mirror the engine's case-insensitive lookup without renaming imported files.
static NSURL *ThiefPhoneFind(NSURL *root, NSString *relative) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *current = root;
    for (NSString *part in [relative componentsSeparatedByString:@"/"]) {
        NSArray<NSURL *> *children = [fm contentsOfDirectoryAtURL:current
            includingPropertiesForKeys:nil options:0 error:nil];
        NSURL *found = nil;
        for (NSURL *child in children)
            if ([child.lastPathComponent caseInsensitiveCompare:part] == NSOrderedSame) {
                found = child;
                break;
            }
        if (!found) return nil;
        current = found;
    }
    return current;
}

static BOOL ThiefPhoneReadableFile(NSURL *url) {
    if (!url) return NO;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSDictionary *attrs = [fm attributesOfItemAtPath:url.path error:nil];
    return [attrs[NSFileType] isEqual:NSFileTypeRegular] &&
        [attrs[NSFileSize] unsignedLongLongValue] > 0 &&
        [fm isReadableFileAtPath:url.path];
}

static BOOL ThiefPhoneHasInterface(NSURL *root) {
    for (NSString *base in @[@"res/", @""]) {
        if (ThiefPhoneReadableFile(ThiefPhoneFind(root,
                [base stringByAppendingString:@"intrface.crf"]))) return YES;
        NSURL *loose = ThiefPhoneFind(root, [base stringByAppendingString:@"intrface"]);
        if (!loose) continue;
        // Localized loose fonts may be one directory below intrface.
        NSDirectoryEnumerator<NSURL *> *entries = [NSFileManager.defaultManager
            enumeratorAtURL:loose includingPropertiesForKeys:nil
            options:NSDirectoryEnumerationSkipsHiddenFiles errorHandler:nil];
        for (NSURL *entry in entries)
            if ([entry.pathExtension caseInsensitiveCompare:@"fon"] == NSOrderedSame &&
                    ThiefPhoneReadableFile(entry)) return YES;
    }
    return NO;
}

static NSString *ThiefPhoneDataIssue(NSURL *root) {
    NSMutableArray<NSString *> *missing = [NSMutableArray new];
    for (NSString *name in @[@"cam.cfg", @"dark.cfg", @"miss8.mis"])
        if (!ThiefPhoneReadableFile(ThiefPhoneFind(root, name))) [missing addObject:name];
    if (!ThiefPhoneHasInterface(root))
        [missing addObject:@"res/intrface.crf (or extracted interface fonts)"];
    return missing.count ? [@"Missing or unreadable: " stringByAppendingString:
        [missing componentsJoinedByString:@", "]] : nil;
}
