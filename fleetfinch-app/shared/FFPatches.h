#import <Foundation/Foundation.h>

extern NSString *const FFPatchFolder;
extern NSString *const FFPatchIndexPath;
extern NSString *const FFPatchJournalPath;
extern NSString *const FFPatchedFolder;
extern NSString *const FFListPatches;
extern NSString *const FFVerbInstall;
extern NSString *const FFVerbUndo;
extern NSString *const FFCheckTrustStore;
extern NSString *const FFCheckRuns;
extern NSString *const FFCheckLoads;
extern NSString *const FFCheckScript;
extern NSString *const FFEntryFile;
extern NSString *const FFEntryLink;
extern NSString *const FFEntryRemove;

@interface FFPatchFile : NSObject

@property(nonatomic, copy) NSString *path;
@property(nonatomic, copy) NSString *source;
@property(nonatomic, copy) NSString *digest;
@property(nonatomic) unsigned mode;
@property(nonatomic) uint64_t size;
@property(nonatomic) uid_t owner;
@property(nonatomic) gid_t group;
@property(nonatomic, copy) NSArray<NSString *> *expects;

@end

@interface FFPatchLink : NSObject

@property(nonatomic, copy) NSString *path;
@property(nonatomic, copy) NSString *target;

@end

@interface FFPatch : NSObject

@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *version;
@property(nonatomic, copy) NSString *about;
@property(nonatomic, copy) NSString *folder;
@property(nonatomic, copy) NSArray<FFPatchFile *> *files;
@property(nonatomic, copy) NSArray<FFPatchLink *> *links;
@property(nonatomic, copy) NSArray<NSString *> *removes;
@property(nonatomic, copy) NSArray<NSString *> *needs;
@property(nonatomic, copy) NSArray<NSString *> *upgrades;
@property(nonatomic, copy) NSArray<NSString *> *restarts;
@property(nonatomic, copy) NSArray<NSDictionary *> *checks;

- (NSString *)name;
- (NSArray<NSString *> *)paths;

@end

NSArray<FFPatch *> *FFBundledPatches(void);
NSDictionary *FFReadPatchJournal(void);
NSDictionary *FFPatchRecord(NSDictionary *journal, NSString *identifier);
BOOL FFPatchIsInstalled(NSDictionary *journal, FFPatch *patch);
BOOL FFPatchAwaitsRestart(NSDictionary *journal, FFPatch *patch);
NSDictionary<NSString *, NSString *> *FFPatchedVersions(NSArray<FFPatch *> *patches,
                                                        NSDictionary *journal);
NSSet<NSString *> *FFPatchedPaths(NSDictionary *journal);
