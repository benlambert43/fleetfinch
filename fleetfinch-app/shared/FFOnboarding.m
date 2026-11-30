#import "FFOnboarding.h"

#import <string.h>
#import <sys/sysctl.h>

#import "FFCleanup.h"

NSString *const FFOnboardingPath = @"/private/var/FleetFinch/onboarding.plist";
NSString *const FFListOnboarding = @"onboarding";
NSString *const FFVerbRun = @"run";
NSString *const FFStepPending = @"pending";
NSString *const FFStepRunning = @"running";
NSString *const FFStepDone = @"done";
NSString *const FFStepFailed = @"failed";
NSString *const FFStepRestart = @"restart";
NSString *const FFOnboardedPackage = @"fleetfinch-onboarding";
NSString *const FFOnboardedVersion = @"1";

static const char *const FFHelperName = "fleetfinch";
static const NSTimeInterval FFSameBoot = 1;
static const NSTimeInterval FFAskSlack = 1;
static const NSTimeInterval FFRestartTakes = 180;

NSDictionary *FFReadOnboarding(void) {
  NSDictionary *record = [NSDictionary dictionaryWithContentsOfFile:FFOnboardingPath];
  return [record isKindOfClass:[NSDictionary class]] ? record : @{};
}

NSArray<NSDictionary *> *FFOnboardingSteps(NSDictionary *record) {
  NSMutableArray<NSDictionary *> *steps = [NSMutableArray new];
  NSArray *listed = record[@"steps"];
  for (NSDictionary *step in [listed isKindOfClass:[NSArray class]] ? listed : @[]) {
    if ([step isKindOfClass:[NSDictionary class]] && [step[@"id"] isKindOfClass:[NSString class]]) {
      [steps addObject:step];
    }
  }
  return steps;
}

NSDictionary *FFOnboardingCurrentStep(NSDictionary *record) {
  for (NSDictionary *step in FFOnboardingSteps(record)) {
    if (![step[@"state"] isEqual:FFStepDone]) {
      return step;
    }
  }
  return nil;
}

NSTimeInterval FFBootSeconds(void) {
  return FFBootTime().timeIntervalSince1970;
}

static BOOL FFThisBoot(id seconds) {
  NSTimeInterval boot = FFBootSeconds();
  return [seconds isKindOfClass:[NSNumber class]] && boot > 0 &&
         fabs([seconds doubleValue] - boot) < FFSameBoot;
}

static BOOL FFIsHelper(id number) {
  if (![number isKindOfClass:[NSNumber class]] || [number intValue] <= 0) {
    return NO;
  }
  struct kinfo_proc entry;
  size_t size = sizeof(entry);
  int name[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, [number intValue]};
  if (sysctl(name, 4, &entry, &size, NULL, 0) != 0 || size < sizeof(entry)) {
    return NO;
  }
  return strncmp(entry.kp_proc.p_comm, FFHelperName, sizeof(entry.kp_proc.p_comm)) == 0;
}

BOOL FFOnboardingIsLive(NSDictionary *record) {
  return [record[@"running"] boolValue] && FFThisBoot(record[@"boot"]) &&
         FFIsHelper(record[@"pid"]);
}

BOOL FFOnboardingIsRestarting(NSDictionary *record) {
  NSDictionary *step = FFOnboardingCurrentStep(record);
  NSDate *asked = step[@"at"];
  return [record[@"running"] boolValue] && [step[@"kind"] isEqual:FFStepRestart] &&
         [step[@"state"] isEqual:FFStepRunning] && FFThisBoot(step[@"boot"]) &&
         [asked isKindOfClass:[NSDate class]] && -asked.timeIntervalSinceNow < FFRestartTakes;
}

BOOL FFOnboardingTook(NSDictionary *record, NSDate *asked) {
  NSDate *taken = record[@"taken"];
  return asked == nil || ([taken isKindOfClass:[NSDate class]] &&
                          [taken timeIntervalSinceDate:asked] > -FFAskSlack);
}
