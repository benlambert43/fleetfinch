#import "FFOnboarder.h"

#import <dlfcn.h>
#import <mach/mach.h>
#import <notify.h>
#import <sys/stat.h>
#import <unistd.h>

#import "FFCleaner.h"
#import "FFCleanup.h"
#import "FFHealth.h"
#import "FFOnboarding.h"
#import "FFPatcher.h"
#import "FFPatches.h"
#import "FFRecords.h"

extern int reboot(int how);
extern int memorystatus_control(uint32_t command, int32_t pid, uint32_t flags, void *buffer,
                                size_t size);

typedef mach_port_t (*FFServerPort)(void);
typedef int (*FFLockStatus)(mach_port_t port, BOOL *locked, BOOL *passcode);
typedef int (*FFLaunchApp)(CFStringRef identifier, CFDictionaryRef options, Boolean suspended);

typedef struct {
  pid_t pid;
  int32_t priority;
  uint64_t data;
  int32_t limit;
  uint32_t state;
} FFPriorityEntry;

static NSString *const FFAppIdentifier = @"com.fleetfinch.app";
static NSString *const FFAppFolder = @"/Applications/FleetFinch.app";
static NSString *const FFSpringBoardServices =
  @"/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices";
static NSString *const FFRestartTool = @"/sbin/reboot";
static NSString *const FFStageStock = @"stock";
static NSString *const FFStageCydia = @"cydia";
static NSString *const FFStagePatches = @"patches";
static NSString *const FFRestartSuffix = @"-restart";
static NSString *const FFNothingToRemove = @"Nothing left to remove";
static const int FFRestartNow = 0;
static const unsigned FFShowRestart = 3;
static const unsigned FFRestartPatience = 60;
static const unsigned FFAnswerWait = 30;
static const NSTimeInterval FFSameBootSlack = 1;
static const NSUInteger FFTimeLength = 5;
static const int64_t FFGuardEvery = NSEC_PER_SEC;
static const int64_t FFGuardSlack = NSEC_PER_SEC / 10;
static const uint32_t FFListPriorities = 1;
static const int32_t FFForegroundPriority = 10;
static const size_t FFPriorityRoom = 16;

static NSMutableDictionary *FFRecord;
static dispatch_source_t FFGuard;
static volatile BOOL FFUnlockOnce;

static NSString *FFCountOf(NSUInteger count, NSString *one, NSString *many) {
  return [NSString stringWithFormat:@"%lu %@", (unsigned long)count, count == 1 ? one : many];
}

static unsigned long long FFLogSize(void) {
  struct stat info;
  return stat(FFLogPath.fileSystemRepresentation, &info) == 0 ? (unsigned long long)info.st_size
                                                               : 0;
}

static BOOL FFIsThisBoot(id seconds) {
  return [seconds isKindOfClass:[NSNumber class]] &&
         fabs([seconds doubleValue] - FFBootSeconds()) < FFSameBootSlack;
}

static NSMutableDictionary *FFLoadRecord(void) {
  NSData *data = [NSData dataWithContentsOfFile:FFOnboardingPath];
  id record = data == nil ? nil
                          : [NSPropertyListSerialization
                              propertyListWithData:data
                                           options:NSPropertyListMutableContainers
                                            format:NULL
                                             error:NULL];
  if (![record isKindOfClass:[NSDictionary class]] ||
      ![record[@"steps"] isKindOfClass:[NSArray class]]) {
    return nil;
  }
  for (id step in record[@"steps"]) {
    if (![step isKindOfClass:[NSDictionary class]]) {
      return nil;
    }
  }
  return record;
}

static void FFSaveRecord(void) {
  [FFRecord writeToFile:FFOnboardingPath atomically:YES];
  chmod(FFOnboardingPath.fileSystemRepresentation, 0644);
  notify_post(FFCleanupChanged.UTF8String);
}

static NSArray<NSMutableDictionary *> *FFSteps(void) {
  return FFRecord[@"steps"];
}

static NSMutableDictionary *FFCurrent(void) {
  for (NSMutableDictionary *step in FFSteps()) {
    if (![step[@"state"] isEqual:FFStepDone]) {
      return step;
    }
  }
  return nil;
}

static BOOL FFIsRestart(NSDictionary *step) {
  return [step[@"kind"] isEqual:FFStepRestart];
}

static NSString *FFPlace(NSMutableDictionary *step) {
  return [NSString stringWithFormat:@"step %lu of %lu",
                                    (unsigned long)[FFSteps() indexOfObject:step] + 1,
                                    (unsigned long)FFSteps().count];
}

static NSUInteger FFPresentOn(NSString *list) {
  NSUInteger present = 0;
  for (FFCleanupGroup *group in FFGroupsOfList(list)) {
    for (NSString *path in group.paths) {
      present += FFStateOfPath(path) == FFItemPresent ? 1 : 0;
    }
  }
  return present;
}

static NSUInteger FFUpgradesLeft(void) {
  NSDictionary *journal = FFReadPatchJournal();
  NSUInteger left = 0;
  for (FFPatch *patch in FFBundledPatches()) {
    left += FFPatchIsInstalled(journal, patch) ? 0 : 1;
  }
  return left;
}

static void FFAddStage(NSMutableArray<NSMutableDictionary *> *steps, NSString *identifier,
                       NSString *title, BOOL needed, NSString *nothing) {
  NSMutableDictionary *step =
    [@{@"id" : identifier, @"title" : title, @"state" : FFStepPending} mutableCopy];
  [steps addObject:step];
  if (!needed) {
    step[@"state"] = FFStepDone;
    step[@"detail"] = nothing;
    return;
  }
  NSMutableDictionary *restart = [@{
    @"id" : [identifier stringByAppendingString:FFRestartSuffix],
    @"title" : @"Restart and check",
    @"state" : FFStepPending,
    @"kind" : FFStepRestart,
  } mutableCopy];
  [steps addObject:restart];
}

static NSMutableArray<NSMutableDictionary *> *FFPlan(void) {
  NSMutableArray<NSMutableDictionary *> *steps = [NSMutableArray new];
  FFAddStage(steps, FFStageStock, @"Remove stock apps and services",
             FFPresentOn(FFListStock) > 0, FFNothingToRemove);
  FFAddStage(steps, FFStageCydia, @"Remove Cydia", FFPresentOn(FFListCydia) > 0,
             FFNothingToRemove);
  FFAddStage(steps, FFStagePatches, @"Install upgrades", FFUpgradesLeft() > 0,
             @"Every upgrade is installed");
  return steps;
}

static void *FFSpringBoard(void) {
  static void *handle;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    handle = dlopen(FFSpringBoardServices.fileSystemRepresentation, RTLD_NOW);
  });
  return handle;
}

static BOOL FFAppIsInFront(void) {
  NSArray<NSNumber *> *pids = FFProcessesUnder(FFAppFolder);
  int size = pids.count > 0 ? memorystatus_control(FFListPriorities, 0, 0, NULL, 0) : 0;
  if (size <= 0) {
    return NO;
  }
  size_t room = (size_t)size + FFPriorityRoom * sizeof(FFPriorityEntry);
  FFPriorityEntry *entries = malloc(room);
  int filled = memorystatus_control(FFListPriorities, 0, 0, entries, room);
  BOOL front = NO;
  for (int index = 0; filled > 0 && index < filled / (int)sizeof(FFPriorityEntry); index++) {
    front = front || ([pids containsObject:@(entries[index].pid)] &&
                      entries[index].priority >= FFForegroundPriority);
  }
  free(entries);
  return front;
}

static void FFBringAppForward(void) {
  void *services = FFSpringBoard();
  FFServerPort port = (FFServerPort)dlsym(services, "SBSSpringBoardServerPort");
  FFLockStatus lockStatus = (FFLockStatus)dlsym(services, "SBGetScreenLockStatus");
  FFLaunchApp launch =
    (FFLaunchApp)dlsym(services, "SBSLaunchApplicationWithIdentifierAndLaunchOptions");
  CFStringRef *unlockKey = dlsym(services, "SBSApplicationLaunchOptionUnlockDeviceKey");
  if (port == NULL || lockStatus == NULL || launch == NULL || unlockKey == NULL) {
    return;
  }
  mach_port_t server = port();
  if (server == MACH_PORT_NULL) {
    return;
  }
  BOOL unlock = FFUnlockOnce;
  BOOL locked = NO;
  BOOL passcode = NO;
  lockStatus(server, &locked, &passcode);
  if (locked && !unlock) {
    return;
  }
  if (!locked && FFAppIsInFront()) {
    FFUnlockOnce = NO;
    return;
  }
  NSDictionary *options = unlock ? @{(__bridge NSString *)*unlockKey : @YES} : @{};
  launch((__bridge CFStringRef)FFAppIdentifier, (__bridge CFDictionaryRef)options, false);
}

static void FFStartGuard(BOOL unlock) {
  FFUnlockOnce = unlock;
  if (FFGuard != nil) {
    return;
  }
  FFGuard = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                   dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
  dispatch_source_set_timer(FFGuard, dispatch_time(DISPATCH_TIME_NOW, 0), FFGuardEvery,
                            FFGuardSlack);
  dispatch_source_set_event_handler(FFGuard, ^{
    @autoreleasepool {
      FFBringAppForward();
    }
  });
  dispatch_resume(FFGuard);
}

static void FFStopGuard(void) {
  FFUnlockOnce = NO;
  if (FFGuard != nil) {
    dispatch_source_cancel(FFGuard);
    FFGuard = nil;
  }
}

static void FFEndOnboarding(NSString *why) {
  FFRecord[@"running"] = @NO;
  FFRecord[@"failed"] = why != nil ? @YES : @NO;
  FFRecord[@"finished"] = [NSDate date];
  FFRecord[@"result"] = why == nil ? @"Onboarding is complete." : @"Onboarding stopped.";
  FFSaveRecord();
  FFStopGuard();
  if (why == nil) {
    FFSay(@"Onboarding is complete.");
  } else {
    FFSay(@"Onboarding stopped: %@", why);
  }
}

void FFStopOnboarding(NSString *why) {
  if (FFRecord == nil) {
    FFRecord = FFLoadRecord();
  }
  if (![FFRecord[@"running"] boolValue]) {
    return;
  }
  NSMutableDictionary *step = FFCurrent();
  step[@"state"] = FFStepFailed;
  step[@"detail"] = why;
  step[@"ended"] = [NSDate date];
  FFEndOnboarding(why);
}

static void FFDoStage(NSMutableDictionary *step) {
  step[@"state"] = FFStepRunning;
  step[@"began"] = [NSDate date];
  [step removeObjectForKey:@"detail"];
  FFSaveRecord();
  FFSay(@"Onboarding, %@: %@.", FFPlace(step), step[@"title"]);
  NSString *stage = step[@"id"];
  int failed = 0;
  if ([stage isEqualToString:FFStageStock]) {
    failed = FFRemove(@[]);
  } else if ([stage isEqualToString:FFStageCydia]) {
    failed = FFRemoveCydia();
  } else if ([stage isEqualToString:FFStagePatches]) {
    failed = FFInstallPatches(@[]);
  } else {
    FFStopOnboarding([NSString stringWithFormat:@"This version of Fleet Finch does not know the "
                                                @"step %@.",
                                                stage]);
    return;
  }
  NSDictionary *progress = FFReadProgress();
  NSString *result =
    [progress[@"result"] isKindOfClass:[NSString class]] ? progress[@"result"] : nil;
  NSArray *problems =
    [progress[@"problems"] isKindOfClass:[NSArray class]] ? progress[@"problems"] : @[];
  if (failed != 0) {
    FFStopOnboarding(problems.firstObject ?: result ?: @"It did not finish.");
    return;
  }
  step[@"state"] = FFStepDone;
  step[@"detail"] = result ?: @"Done";
  step[@"ended"] = [NSDate date];
  FFSaveRecord();
}

static void FFRestart(NSMutableDictionary *step) {
  step[@"state"] = FFStepRunning;
  step[@"detail"] = @"Restarting";
  step[@"boot"] = @(FFBootSeconds());
  step[@"at"] = [NSDate date];
  FFSaveRecord();
  FFSay(@"Onboarding, %@: restarting the device.", FFPlace(step));
  sleep(FFShowRestart);
  sync();
  if (FFRunTool(@[ FFRestartTool ]) == 0) {
    sleep(FFRestartPatience);
  }
  sync();
  reboot(FFRestartNow);
  FFStopOnboarding(@"The device could not be restarted.");
}

static void FFAdvance(void) {
  while ([FFRecord[@"running"] boolValue]) {
    NSMutableDictionary *step = FFCurrent();
    if (step == nil) {
      FFEndOnboarding(nil);
      return;
    }
    if (FFIsRestart(step)) {
      FFRestart(step);
      return;
    }
    FFDoStage(step);
  }
}

static void FFTakeOver(BOOL asked) {
  FFRecord[@"pid"] = @(getpid());
  FFRecord[@"boot"] = @(FFBootSeconds());
  if (asked) {
    FFRecord[@"taken"] = [NSDate date];
  }
  NSMutableDictionary *step = FFCurrent();
  BOOL running = [step[@"state"] isEqual:FFStepRunning];
  if (FFIsRestart(step) && running && !FFIsThisBoot(step[@"boot"])) {
    step[@"detail"] = @"Checking that the device can still be reached";
  } else if (!FFIsRestart(step) && running) {
    step[@"state"] = FFStepPending;
    [step removeObjectForKey:@"detail"];
  }
  FFSaveRecord();
}

BOOL FFResumeOnboarding(void) {
  NSMutableDictionary *record = FFLoadRecord();
  if (![record[@"running"] boolValue]) {
    return NO;
  }
  FFRecord = record;
  FFTakeOver(NO);
  FFSay(@"Onboarding goes on after the restart, at %@.", FFPlace(FFCurrent()));
  FFStartGuard(YES);
  return YES;
}

void FFGoOnWithOnboarding(void) {
  if (![FFRecord[@"running"] boolValue]) {
    return;
  }
  NSMutableDictionary *step = FFCurrent();
  if (FFIsRestart(step) && [step[@"state"] isEqual:FFStepRunning] &&
      !FFIsThisBoot(step[@"boot"])) {
    NSString *day = FFFormatDay(FFBootTime());
    step[@"state"] = FFStepDone;
    step[@"detail"] =
      [NSString stringWithFormat:@"Restarted at %@ and can still be reached",
                                 [day substringFromIndex:day.length - FFTimeLength]];
    step[@"ended"] = [NSDate date];
    FFSaveRecord();
    FFSay(@"Onboarding: the device restarted and can still be reached.");
  }
  FFAdvance();
}

void FFRunOnboarding(void) {
  if ([FFRecord[@"running"] boolValue]) {
    FFRecord[@"taken"] = [NSDate date];
    FFSaveRecord();
    FFSay(@"Onboarding is already running.");
    return;
  }
  NSMutableDictionary *old = FFLoadRecord();
  if ([old[@"running"] boolValue]) {
    FFRecord = old;
    FFTakeOver(YES);
    FFSay(@"Onboarding goes on at %@.", FFPlace(FFCurrent()));
  } else {
    unsigned long long from = FFLogSize();
    NSDate *now = [NSDate date];
    FFRecord = [@{
      @"running" : @YES,
      @"started" : now,
      @"log" : @(from),
      @"steps" : FFPlan(),
    } mutableCopy];
    FFTakeOver(YES);
    FFSay(@"Onboarding started, with %lu steps.", (unsigned long)FFSteps().count);
  }
  FFStartGuard(NO);
  FFGoOnWithOnboarding();
}

BOOL FFOnboardingIsFinished(NSString **left) {
  NSString *waiting = nil;
  NSUInteger stock = FFPresentOn(FFListStock);
  NSUInteger cydia = FFPresentOn(FFListCydia);
  NSUInteger upgrades = FFUpgradesLeft();
  if (stock + cydia + upgrades > 0) {
    waiting = [NSString
      stringWithFormat:@"%@ of the stock apps and services, %@ of Cydia and %@ are left to do",
                       FFCountOf(stock, @"thing", @"things"),
                       FFCountOf(cydia, @"thing", @"things"),
                       FFCountOf(upgrades, @"upgrade", @"upgrades")];
  }
  for (NSDictionary *batch in FFReadJournal()[@"batches"]) {
    if (waiting == nil && batch[@"restored"] == nil && batch[@"permanent"] == nil) {
      waiting = [NSString stringWithFormat:@"batch %@ has not been through a restart and its "
                                           @"check",
                                           batch[@"id"]];
    }
  }
  for (NSDictionary *record in FFReadPatchJournal()[@"patches"]) {
    if (waiting == nil && record[@"undone"] == nil && record[@"permanent"] == nil) {
      waiting = [NSString stringWithFormat:@"%@ %@ has not been through a restart and its check",
                                           record[@"title"], record[@"version"]];
    }
  }
  if (left != NULL) {
    *left = waiting;
  }
  return waiting == nil;
}

void FFMarkOnboarded(void) {
  if (FFBaseProvides(FFOnboardedPackage) || !FFOnboardingIsFinished(NULL)) {
    return;
  }
  NSString *problem = FFProvideOnBase(FFOnboardedPackage, FFOnboardedVersion);
  if (problem != nil) {
    FFSay(@"Onboarding is finished, but dpkg was not told: %@.", problem);
  } else {
    FFSay(@"Onboarding is finished and permanent. %@ now provides %@ %@, which other Fleet "
          @"Finch packages depend on.",
          FFBasePackage, FFOnboardedPackage, FFOnboardedVersion);
  }
}

static int FFPrintDone(void) {
  NSString *left = nil;
  if (!FFOnboardingIsFinished(&left)) {
    printf("Onboarding is not finished: %s.\n", left.UTF8String);
    return 1;
  }
  BOOL told = FFBaseProvides(FFOnboardedPackage);
  printf("Onboarding is finished and permanent%s.\n",
         told ? "" : ", but dpkg has not been told yet; the helper does that when it next runs");
  return told ? 0 : 1;
}

static void FFPrintOnboarding(void) {
  NSDictionary *record = FFReadOnboarding();
  NSArray<NSDictionary *> *steps = FFOnboardingSteps(record);
  if (steps.count == 0) {
    printf("Onboarding has not been run on this device.\n");
  } else if ([record[@"running"] boolValue]) {
    printf("Running since %s%s.\n", FFFormatDay(record[@"started"]).UTF8String,
           FFOnboardingIsLive(record) ? "" : ", but the helper is not working on it now");
  } else {
    printf("%s %s\n", FFFormatDay(record[@"finished"]).UTF8String,
           [record[@"result"] description].UTF8String);
  }
  NSUInteger number = 0;
  for (NSDictionary *step in steps) {
    number += 1;
    NSString *detail = [step[@"detail"] isKindOfClass:[NSString class]] ? step[@"detail"] : nil;
    printf("  %lu. %s: %s%s%s\n", (unsigned long)number, [step[@"title"] description].UTF8String,
           [step[@"state"] description].UTF8String, detail != nil ? ", " : "",
           detail != nil ? detail.UTF8String : "");
  }
  printf("Left to do: %s of the stock apps and services, %s of Cydia, %s.\n",
         FFCountOf(FFPresentOn(FFListStock), @"thing", @"things").UTF8String,
         FFCountOf(FFPresentOn(FFListCydia), @"thing", @"things").UTF8String,
         FFCountOf(FFUpgradesLeft(), @"upgrade", @"upgrades").UTF8String);
}

static int FFFollowOnboarding(void) {
  if (getuid() != 0) {
    fprintf(stderr, "fleetfinch: only root may run onboarding\n");
    return 1;
  }
  NSDate *asked = [NSDate date];
  unsigned long long shown = FFLogSize();
  NSString *request = FFSendRequest(FFListOnboarding, FFVerbRun, @[]);
  if (request == nil) {
    fprintf(stderr, "fleetfinch: the request could not be written\n");
    return 1;
  }
  BOOL begun = NO;
  for (unsigned waited = 0;; waited++) {
    sleep(1);
    NSFileHandle *log = [NSFileHandle fileHandleForReadingAtPath:FFLogPath];
    [log seekToFileOffset:shown];
    NSData *fresh = [log readDataToEndOfFile];
    [log closeFile];
    if (fresh.length > 0) {
      shown += fresh.length;
      fwrite(fresh.bytes, 1, fresh.length, stdout);
      fflush(stdout);
    }
    NSDictionary *record = FFReadOnboarding();
    begun = begun || FFOnboardingTook(record, asked);
    if (begun && ![record[@"running"] boolValue]) {
      return [record[@"failed"] boolValue] ? 1 : 0;
    }
    if (!begun && waited >= FFAnswerWait) {
      [[NSFileManager defaultManager] removeItemAtPath:request error:NULL];
      fprintf(stderr, "fleetfinch: the helper that launchd runs did not answer\n");
      return 1;
    }
  }
}

int FFOnboardingCommand(NSArray<NSString *> *arguments) {
  NSString *verb = arguments.firstObject ?: @"status";
  if ([verb isEqualToString:@"status"]) {
    FFPrintOnboarding();
    return 0;
  }
  if ([verb isEqualToString:FFVerbRun]) {
    return FFFollowOnboarding();
  }
  if ([verb isEqualToString:@"done"]) {
    return FFPrintDone();
  }
  fprintf(stderr, "fleetfinch: onboarding does not know how to %s\n", verb.UTF8String);
  return 1;
}
