#import <Foundation/Foundation.h>

#import "FFCleanup.h"
#import "FFDependencies.h"
#import "FFOnboarding.h"
#import "FFPatches.h"

extern NSString *const FFStoreChanged;

@interface FFListStatus : NSObject

@property(nonatomic, readonly) FFCleanupCount *total;
@property(nonatomic, readonly) BOOL measured;
@property(nonatomic, readonly) float part;

- (FFCleanupCount *)countOfGroup:(NSString *)identifier;
- (BOOL)groupIsMeasured:(NSString *)identifier;
- (FFItemState)stateOfPath:(NSString *)path;
- (NSNumber *)sizeOfPath:(NSString *)path;

@end

@interface FFStore : NSObject

@property(nonatomic, readonly) NSString *activity;
@property(nonatomic, readonly) float fraction;
@property(nonatomic, readonly) NSDictionary *progress;
@property(nonatomic, readonly) uint64_t room;
@property(nonatomic, readonly) BOOL lifted;
@property(nonatomic, readonly) NSDate *liftedAt;
@property(nonatomic, readonly) NSArray<FFLiftedComponent *> *components;
@property(nonatomic, readonly) FFDependencyList *dependencies;
@property(nonatomic, readonly) NSArray<FFPatch *> *patches;
@property(nonatomic, readonly) NSDictionary *onboarding;

+ (instancetype)shared;
- (NSArray<FFCleanupGroup *> *)groupsOfList:(NSString *)list;
- (FFListStatus *)statusOfList:(NSString *)list;
- (BOOL)listIsTested:(NSString *)list;
- (BOOL)listAwaitsRestart:(NSString *)list;
- (BOOL)isMissing:(NSString *)path;
- (NSUInteger)missingInComponent:(FFLiftedComponent *)component;
- (NSDictionary<NSString *, NSString *> *)packagesOfComponent:(NSString *)identifier;
- (NSString *)versionOfPackage:(NSString *)identifier;
- (NSString *)versionOfSystemItem:(NSString *)identifier;
- (BOOL)patchIsInstalled:(FFPatch *)patch;
- (BOOL)patchAwaitsRestart:(FFPatch *)patch;
- (NSArray<FFPatch *> *)pendingPatches;
- (BOOL)hasRead;
- (BOOL)isOnboarded;
- (void)refresh;
- (void)measureList:(NSString *)list first:(NSString *)group;

@end
