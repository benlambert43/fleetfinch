#import <Foundation/Foundation.h>

@class FFLiftedComponent;

NSArray<NSString *> *FFMissingFromComponent(FFLiftedComponent *component);
NSArray<NSString *> *FFLiftedMissing(void);
NSArray<NSString *> *FFLiftedChanged(void);
NSString *FFWriteLift(NSDictionary<NSString *, NSString *> *versions);
void FFForgetLift(void);
