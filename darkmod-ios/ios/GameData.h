#import <Foundation/Foundation.h>

NSURL *TDMGameDirectory(NSError **error);
BOOL TDMHasGameData(NSURL *root);
BOOL TDMImportGameFolder(NSURL *source, NSError **error);
