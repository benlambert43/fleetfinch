#import <Foundation/Foundation.h>

int FFPatchesCommand(NSArray<NSString *> *arguments);
int FFInstallPatches(NSArray<NSString *> *words);
void FFSettleUnfinishedPatches(void);
BOOL FFPatchesAreOnTrial(void);
NSDictionary *FFPatchTrialReach(void);
NSString *FFPatchTrialNames(void);
NSString *FFPatchTrialProblem(void);
void FFMarkPatchesSurvived(void);
void FFMakePatchesPermanent(void);
NSUInteger FFUndoPatchesOnTrial(NSString *why, NSMutableArray<NSString *> *problems);
