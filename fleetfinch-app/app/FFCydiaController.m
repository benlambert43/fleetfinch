#import "FFCydiaController.h"

#import "FFCleanup.h"
#import "FFCleanupGroupController.h"
#import "FFKeptController.h"
#import "FFStore.h"

static const NSTimeInterval FFHelperPatience = 30;

static NSString *FFThings(NSUInteger count) {
  return [NSString stringWithFormat:@"%lu %@", (unsigned long)count,
                                    count == 1 ? @"thing" : @"things"];
}

static BOOL FFIsOurs(NSDictionary *record) {
  return [record[@"list"] isEqual:FFListCydia];
}

static NSString *FFStateOfCydia(FFListStatus *status) {
  if (status == nil) {
    return @"Checking";
  }
  FFCleanupCount *total = status.total;
  if (total.present == 0) {
    return total.removed > 0 || [FFStore shared].lifted ? @"Removed" : @"Not installed";
  }
  return total.removed > 0 ? @"Partly removed" : @"Installed";
}

NSString *FFCydiaSummary(void) {
  return FFStateOfCydia([[FFStore shared] statusOfList:FFListCydia]);
}

@implementation FFCydiaController {
  NSDate *_asked;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    self.title = @"Cydia";
  }
  return self;
}

- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  [[FFStore shared] refresh];
  [[FFStore shared] measureList:FFListCydia first:nil];
}

- (FFListStatus *)status {
  return [[FFStore shared] statusOfList:FFListCydia];
}

- (BOOL)working {
  NSDictionary *progress = [FFStore shared].progress;
  if ([progress[@"running"] boolValue]) {
    return YES;
  }
  NSDate *finished = progress[@"finished"];
  BOOL answered = [finished isKindOfClass:[NSDate class]] && _asked != nil &&
                  [finished compare:_asked] != NSOrderedAscending;
  return _asked != nil && !answered && -_asked.timeIntervalSinceNow < FFHelperPatience;
}

- (NSString *)amount:(NSUInteger)count bytes:(uint64_t)bytes measured:(BOOL)measured {
  if (count == 0) {
    return @"Nothing";
  }
  return measured ? [NSString stringWithFormat:@"%@, %@", FFThings(count), FFFormatBytes(bytes)]
                  : FFThings(count);
}

- (void)ask:(NSString *)verb title:(NSString *)title message:(NSString *)message {
  UIAlertController *alert =
    [UIAlertController alertControllerWithTitle:title
                                        message:message
                                 preferredStyle:UIAlertControllerStyleAlert];
  __weak FFCydiaController *weak = self;
  [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                            style:UIAlertActionStyleCancel
                                          handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:title
                                            style:UIAlertActionStyleDestructive
                                          handler:^(UIAlertAction *action) {
                                            [weak send:verb];
                                          }]];
  [self presentViewController:alert animated:YES completion:nil];
}

- (void)send:(NSString *)verb {
  _asked = FFSendRequest(FFListCydia, verb, @[]) != nil ? [NSDate date] : nil;
  [self reload];
  __weak FFCydiaController *weak = self;
  dispatch_time_t later =
    dispatch_time(DISPATCH_TIME_NOW, (int64_t)((FFHelperPatience + 1) * NSEC_PER_SEC));
  dispatch_after(later, dispatch_get_main_queue(), ^{
    [weak reload];
  });
}

- (NSString *)caution {
  if ([[FFStore shared] listIsTested:FFListCydia]) {
    return @"";
  }
  return [NSString stringWithFormat:@" This was tested on other devices, not on %@ with iOS %@.",
                                    FFDeviceModel(), FFSystemVersion()];
}

- (FFSection *)summarySection {
  FFListStatus *status = [self status];
  FFCleanupCount *total = status.total;
  NSDictionary *progress = [FFStore shared].progress;
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  NSString *removed = [self amount:total.removed bytes:total.removedBytes measured:status.measured];
  NSString *present = [self amount:total.present bytes:total.presentBytes measured:status.measured];
  [rows addObject:[FFRow rowWithTitle:@"Cydia" detail:FFStateOfCydia(status)]];
  [rows addObject:[FFRow rowWithTitle:@"Copies kept" detail:status != nil ? removed : @"Checking"]];
  [rows addObject:[FFRow rowWithTitle:@"Still installed"
                               detail:status != nil ? present : @"Checking"]];
  if ([progress[@"running"] boolValue] && !FFIsOurs(progress)) {
    [rows addObject:[FFRow rowWithTitle:@"Working" detail:@"On stock apps and services"]];
  } else if ([progress[@"running"] boolValue]) {
    BOOL removing = [progress[@"verb"] isEqual:FFVerbRemove];
    NSString *step = [NSString stringWithFormat:@"%@ of %@: %@", progress[@"done"],
                                                progress[@"total"], progress[@"current"]];
    [rows addObject:[FFRow rowWithTitle:removing ? @"Removing" : @"Putting back" detail:step]];
  } else if ([self working]) {
    [rows addObject:[FFRow rowWithTitle:@"Working" detail:@"Waiting for the helper"]];
  }
  NSString *about = @"Removes Cydia with its package library, its start-up service and what it "
                    @"stored. The untether, OpenSSH, the shell and dpkg came from Cydia too. "
                    @"They stay, and Fleet Finch keeps them itself from then on.";
  return [FFSection sectionWithTitle:nil
                                rows:rows
                              footer:[about stringByAppendingString:[self caution]]];
}

- (FFSection *)keptSection {
  FFStore *store = [FFStore shared];
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  __weak FFCydiaController *weak = self;
  for (FFLiftedComponent *component in store.components) {
    NSUInteger missing = [store missingInComponent:component];
    NSString *said = store.lifted ? @"Kept by Fleet Finch" : @"Still Cydia's";
    if (missing > 0) {
      said = [NSString stringWithFormat:@"%lu missing", (unsigned long)missing];
    }
    [rows addObject:[FFRow rowWithTitle:component.title
                                 detail:said
                                 action:^{
                                   FFKeptController *page =
                                     [[FFKeptController alloc] initWithComponent:component];
                                   [weak.navigationController pushViewController:page animated:YES];
                                 }]];
  }
  return [FFSection sectionWithTitle:@"What Stays" rows:rows footer:nil];
}

- (FFSection *)groupSection {
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  __weak FFCydiaController *weak = self;
  FFListStatus *status = [self status];
  for (FFCleanupGroup *group in [[FFStore shared] groupsOfList:FFListCydia]) {
    FFCleanupCount *count = [status countOfGroup:group.identifier];
    NSString *said = count.present > 0
      ? [self amount:count.present
               bytes:count.presentBytes
            measured:[status groupIsMeasured:group.identifier]]
      : (count.removed > 0 ? @"Removed" : @"Not here");
    [rows addObject:[FFRow rowWithTitle:group.title
                                 detail:said
                                 action:^{
                                   FFCleanupGroupController *page =
                                     [[FFCleanupGroupController alloc] initWithGroup:group];
                                   [weak.navigationController pushViewController:page animated:YES];
                                 }]];
  }
  return [FFSection sectionWithTitle:@"What Goes" rows:rows footer:nil];
}

- (NSString *)lastRun {
  FFStore *store = [FFStore shared];
  NSDictionary *progress = store.progress;
  NSDate *finished = progress[@"finished"];
  NSMutableArray<NSString *> *said = [NSMutableArray new];
  if (_asked != nil && ![self working] &&
      (![finished isKindOfClass:[NSDate class]] ||
       [finished compare:_asked] == NSOrderedAscending)) {
    [said addObject:@"The helper did not answer. Restart the device and try again."];
  }
  if (FFIsOurs(progress) && [finished isKindOfClass:[NSDate class]] &&
      [progress[@"result"] isKindOfClass:[NSString class]]) {
    [said addObject:[NSString stringWithFormat:@"Last run, %@: %@", FFFormatDay(finished),
                                               progress[@"result"]]];
    NSArray *problems = progress[@"problems"];
    if ([problems isKindOfClass:[NSArray class]] && problems.count > 0) {
      [said addObject:[NSString stringWithFormat:@"%@ to look at. The first: %@",
                                                 FFThings(problems.count), problems.firstObject]];
    }
  }
  if ([store listAwaitsRestart:FFListCydia]) {
    [said addObject:@"Cydia's removal has not been through a restart. If the device cannot be "
                    @"reached after its next restart, Cydia is put back by itself."];
  }
  return said.count > 0 ? [said componentsJoinedByString:@"\n\n"] : nil;
}

- (FFSection *)actionSection {
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  __weak FFCydiaController *weak = self;
  FFCleanupCount *total = [self status].total;
  BOOL idle = ![self working];
  if (idle && total.present > 0) {
    NSString *message = [NSString stringWithFormat:@"The untether, OpenSSH, the shell and dpkg "
                                                   @"stay. Cydia goes, and a copy of all but its "
                                                   @"caches is kept so that it can be put back.%@",
                                                   [self caution]];
    [rows addObject:[FFRow buttonWithTitle:@"Remove Cydia"
                               destructive:YES
                                    action:^{
                                      [weak ask:FFVerbRemove title:@"Remove" message:message];
                                    }]];
  }
  if (idle && total.removed > 0) {
    NSString *message = @"Cydia is copied back to where it was, and its packages are entered in "
                        @"dpkg's records again. It downloads its package lists again when it is "
                        @"opened.";
    [rows addObject:[FFRow buttonWithTitle:@"Put Cydia Back"
                               destructive:NO
                                    action:^{
                                      [weak ask:FFVerbRestore title:@"Put Back" message:message];
                                    }]];
  }
  if (rows.count == 0) {
    [rows addObject:[FFRow rowWithTitle:idle ? @"Nothing to do" : @"Working" detail:nil]];
  }
  return [FFSection sectionWithTitle:nil rows:rows footer:[self lastRun]];
}

- (NSArray<FFSection *> *)buildSections {
  if ([self status] == nil) {
    return @[ [self summarySection] ];
  }
  return @[
    [self summarySection], [self keptSection], [self groupSection], [self actionSection]
  ];
}

@end
