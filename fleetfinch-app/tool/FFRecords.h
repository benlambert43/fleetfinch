#import <Foundation/Foundation.h>

extern NSString *const FFBasePackage;

BOOL FFRecordsAreSetAside(void);
NSDictionary<NSString *, NSString *> *FFInstalledPackages(void);
NSString *FFSetRecordsAside(NSArray<NSString *> *names, NSArray<NSString *> *prefixes,
                            NSArray<NSString *> *provided, NSString *version, NSUInteger *count);
NSString *FFReturnRecords(NSUInteger *count);
NSString *FFRefreshBaseVersions(NSDictionary<NSString *, NSString *> *patched);
BOOL FFBaseProvides(NSString *name);
NSString *FFProvideOnBase(NSString *name, NSString *version);
