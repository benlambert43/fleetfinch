#import <Foundation/Foundation.h>

#import "FFCleanup.h"

@interface FFDependency : NSObject

@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *current;
@property(nonatomic, copy) NSString *successor;
@property(nonatomic, copy) NSArray<NSString *> *needs;
@property(nonatomic, copy) NSArray<NSString *> *parts;

@end

@interface FFDependencyList : NSObject

@property(nonatomic, copy) NSArray<FFDependency *> *packages;
@property(nonatomic, copy) NSString *checked;

@end

FFDependencyList *FFReadDependencies(NSArray<FFLiftedComponent *> *components);
NSDictionary<NSString *, NSString *> *FFInstalledVersions(void);
BOOL FFVersionIsNewer(NSString *version, NSString *than);
