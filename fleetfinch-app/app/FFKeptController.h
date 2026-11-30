#import "FFListController.h"

@class FFLiftedComponent;

NSUInteger FFMissingCount(FFLiftedComponent *component);

@interface FFKeptController : FFListController

- (instancetype)initWithComponent:(FFLiftedComponent *)component;

@end
