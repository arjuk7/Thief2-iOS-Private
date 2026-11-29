#import "PhoneResources.h"
#include <stdio.h>
#include <stdlib.h>

static void require(BOOL ok, NSString *message) {
    if (!ok) { fprintf(stderr, "FAIL: %s\n", message.UTF8String); exit(1); }
}
static void put(NSURL *root, NSString *name) {
    NSURL *url = [root URLByAppendingPathComponent:name];
    [NSFileManager.defaultManager createDirectoryAtURL:url.URLByDeletingLastPathComponent
        withIntermediateDirectories:YES attributes:nil error:nil];
    require([@"fixture" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil], name);
}
int main(void) {
    @autoreleasepool {
        NSURL *root = [NSURL fileURLWithPath:[NSTemporaryDirectory()
            stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
        NSString *issue = ThiefPhoneDataIssue(root);
        require([issue containsString:@"cam.cfg"] && [issue containsString:@"intrface.crf"],
            @"Empty folder must report configuration and interface resources");
        for (NSString *name in @[@"CAM.CFG", @"DARK.CFG", @"MISS8.MIS"]) put(root,name);
        issue = ThiefPhoneDataIssue(root);
        require([issue containsString:@"intrface.crf"] && ![issue containsString:@"cam.cfg"],
            @"Case-insensitive configs alone must not pass readiness");
        put(root, @"RES/INTRFACE.CRF");
        require(ThiefPhoneDataIssue(root) == nil, @"Uppercase retail archive layout");
        [NSFileManager.defaultManager removeItemAtURL:[root URLByAppendingPathComponent:@"RES"]
            error:nil];
        put(root, @"intrface.crf");
        require(ThiefPhoneDataIssue(root) == nil, @"Root archive layout");
        [@"" writeToURL:[root URLByAppendingPathComponent:@"intrface.crf"] atomically:YES
            encoding:NSUTF8StringEncoding error:nil];
        require(ThiefPhoneDataIssue(root) != nil, @"An empty archive must not pass readiness");
        put(root, @"Res/Intrface/English/SMALFONT.FON");
        require(ThiefPhoneDataIssue(root) == nil, @"Extracted localized interface fonts");
        [NSFileManager.defaultManager removeItemAtURL:[root URLByAppendingPathComponent:@"DARK.CFG"]
            error:nil];
        require([ThiefPhoneDataIssue(root) containsString:@"dark.cfg"], @"Missing game configuration");
        // The check must be read-only, including for config files with legacy paths.
        require([[NSString stringWithContentsOfURL:[root URLByAppendingPathComponent:@"CAM.CFG"]
            encoding:NSUTF8StringEncoding error:nil] isEqual:@"fixture"], @"Preserve imported configuration");
        [NSFileManager.defaultManager removeItemAtURL:root error:nil];
        puts("PASS: 8 iPhone import readiness checks");
    }
    return 0;
}
