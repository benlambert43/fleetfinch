#import <Foundation/Foundation.h>

int FFOnboardingCommand(NSArray<NSString *> *arguments);
void FFRunOnboarding(void);
BOOL FFResumeOnboarding(void);
void FFGoOnWithOnboarding(void);
void FFStopOnboarding(NSString *why);
BOOL FFOnboardingIsFinished(NSString **left);
void FFMarkOnboarded(void);
