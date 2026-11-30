#import <UIKit/UIKit.h>

@interface FFOnboardingController : UIViewController

+ (void)showAfterAsking:(NSDate *)asked;
+ (void)showIfLive:(NSDictionary *)record;

@end
