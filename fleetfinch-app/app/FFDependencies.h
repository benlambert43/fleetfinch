#import <Foundation/Foundation.h>

#import "FFCleanup.h"

@interface FFDependency : NSObject

@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *current;
@property(nonatomic, copy) NSString *successor;
@property(nonatomic, copy) NSArray<NSString *> *needs;
@property(nonatomic, copy) NSArray<NSString *> *parts;
@property(nonatomic, copy) NSString *recorded;
@property(nonatomic, copy) NSString *plist;
@property(nonatomic, copy) NSString *key;
@property(nonatomic, copy) NSString *file;
@property(nonatomic, copy) NSString *upgrade;

@end

@interface FFDependencyList : NSObject

@property(nonatomic, copy) NSArray<FFDependency *> *packages;
@property(nonatomic, copy) NSString *checked;
@property(nonatomic, copy) NSArray<FFDependency *> *system;
@property(nonatomic, copy) NSArray<NSString *> *apps;
@property(nonatomic, copy) NSString *model;
@property(nonatomic, copy) NSString *build;

@end

FFDependencyList *FFReadDependencies(NSArray<FFLiftedComponent *> *components);
NSDictionary<NSString *, NSString *> *FFInstalledVersions(void);
NSString *FFSystemBuild(void);
NSDictionary<NSString *, NSString *> *FFSystemVersions(
  FFDependencyList *list, NSString *build, NSDictionary<NSString *, NSString *> *packages);
BOOL FFVersionIsNewer(NSString *version, NSString *than);
