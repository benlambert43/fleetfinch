#import <Foundation/Foundation.h>

extern NSString *const FFPatchFolder;
extern NSString *const FFPatchIndexPath;
extern NSString *const FFPatchJournalPath;
extern NSString *const FFPatchedFolder;
extern NSString *const FFListPatches;
extern NSString *const FFVerbInstall;
extern NSString *const FFVerbUndo;
extern NSString *const FFCheckTrustStore;

@interface FFPatchFile : NSObject

@property(nonatomic, copy) NSString *path;
@property(nonatomic, copy) NSString *source;
@property(nonatomic, copy) NSString *digest;
@property(nonatomic) unsigned mode;
@property(nonatomic) uint64_t size;

@end

@interface FFPatch : NSObject

@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *version;
@property(nonatomic, copy) NSString *about;
@property(nonatomic, copy) NSString *folder;
@property(nonatomic, copy) NSArray<FFPatchFile *> *files;
@property(nonatomic, copy) NSArray<NSString *> *restarts;
@property(nonatomic, copy) NSArray<NSDictionary *> *checks;

- (NSString *)name;

@end

NSArray<FFPatch *> *FFBundledPatches(void);
NSDictionary *FFReadPatchJournal(void);
NSDictionary *FFPatchRecord(NSDictionary *journal, NSString *identifier);
BOOL FFPatchIsInstalled(NSDictionary *journal, FFPatch *patch);
BOOL FFPatchAwaitsRestart(NSDictionary *journal, FFPatch *patch);
