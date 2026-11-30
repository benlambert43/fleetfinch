#import <Foundation/Foundation.h>

extern NSString *const FFOnboardingPath;
extern NSString *const FFListOnboarding;
extern NSString *const FFVerbRun;
extern NSString *const FFStepPending;
extern NSString *const FFStepRunning;
extern NSString *const FFStepDone;
extern NSString *const FFStepFailed;
extern NSString *const FFStepRestart;

NSDictionary *FFReadOnboarding(void);
NSArray<NSDictionary *> *FFOnboardingSteps(NSDictionary *record);
NSDictionary *FFOnboardingCurrentStep(NSDictionary *record);
BOOL FFOnboardingIsLive(NSDictionary *record);
BOOL FFOnboardingIsRestarting(NSDictionary *record);
BOOL FFOnboardingTook(NSDictionary *record, NSDate *asked);
NSTimeInterval FFBootSeconds(void);
