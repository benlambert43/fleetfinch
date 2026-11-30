#import "FFCleanupController.h"

#import "FFCleanup.h"
#import "FFCleanupGroupController.h"
#import "FFStore.h"

static const NSTimeInterval FFHelperPatience = 30;

static NSString *FFThings(NSUInteger count) {
  return [NSString stringWithFormat:@"%lu %@", (unsigned long)count,
                                    count == 1 ? @"thing" : @"things"];
}

static BOOL FFIsOurs(NSDictionary *record) {
  return ![record[@"list"] isEqual:FFListCydia];
}

NSString *FFCleanupSummary(void) {
  FFListStatus *status = [[FFStore shared] statusOfList:FFListStock];
  if (status == nil) {
    return @"Checking";
  }
  FFCleanupCount *total = status.total;
  NSUInteger listed = total.present + total.removed;
  if (listed == 0) {
    return @"Nothing listed";
  }
  if (total.removed == 0) {
    return @"Not removed";
  }
  return [NSString stringWithFormat:@"%lu of %lu removed", (unsigned long)total.removed,
                                    (unsigned long)listed];
}

@implementation FFCleanupController {
  NSDate *_asked;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    self.title = @"Stock Apps and Services";
  }
  return self;
}

- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  [[FFStore shared] refresh];
  [[FFStore shared] measureList:FFListStock first:nil];
}

- (FFListStatus *)status {
  return [[FFStore shared] statusOfList:FFListStock];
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
  __weak FFCleanupController *weak = self;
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
  _asked = FFSendRequest(FFListStock, verb, @[]) != nil ? [NSDate date] : nil;
  [self reload];
  __weak FFCleanupController *weak = self;
  dispatch_time_t later =
    dispatch_time(DISPATCH_TIME_NOW, (int64_t)((FFHelperPatience + 1) * NSEC_PER_SEC));
  dispatch_after(later, dispatch_get_main_queue(), ^{
    [weak reload];
  });
}

- (NSString *)caution {
  if ([[FFStore shared] listIsTested:FFListStock]) {
    return @"";
  }
  return [NSString stringWithFormat:@" This list was tested on other devices, not on %@ with "
                                    @"iOS %@.",
                                    FFDeviceModel(), FFSystemVersion()];
}

- (FFSection *)summarySection {
  FFStore *store = [FFStore shared];
  FFListStatus *status = [self status];
  FFCleanupCount *total = status.total;
  NSDictionary *progress = store.progress;
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  NSString *removed = [self amount:total.removed bytes:total.removedBytes measured:status.measured];
  NSString *present = [self amount:total.present bytes:total.presentBytes measured:status.measured];
  [rows addObject:[FFRow rowWithTitle:@"Removed" detail:status != nil ? removed : @"Checking"]];
  [rows addObject:[FFRow rowWithTitle:@"Still installed"
                               detail:status != nil ? present : @"Checking"]];
  [rows addObject:[FFRow rowWithTitle:@"Free on the system volume"
                               detail:status != nil ? FFFormatBytes(store.room) : @"Checking"]];
  if ([progress[@"running"] boolValue] && !FFIsOurs(progress)) {
    [rows addObject:[FFRow rowWithTitle:@"Working" detail:@"On Cydia"]];
  } else if ([progress[@"running"] boolValue]) {
    BOOL removing = [progress[@"verb"] isEqual:FFVerbRemove];
    NSString *step = [NSString stringWithFormat:@"%@ of %@: %@", progress[@"done"],
                                                progress[@"total"], progress[@"current"]];
    [rows addObject:[FFRow rowWithTitle:removing ? @"Removing" : @"Putting back" detail:step]];
  } else if ([self working]) {
    [rows addObject:[FFRow rowWithTitle:@"Working" detail:@"Waiting for the helper"]];
  }
  NSString *about = @"Removes the stock apps and services this device has been tested without. "
                    @"Safari and Settings stay. Each thing is copied to the data volume first, "
                    @"so it can be put back.";
  return [FFSection sectionWithTitle:nil
                                rows:rows
                              footer:[about stringByAppendingString:[self caution]]];
}

- (FFSection *)groupSection {
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  __weak FFCleanupController *weak = self;
  FFListStatus *status = [self status];
  for (FFCleanupGroup *group in [[FFStore shared] groupsOfList:FFListStock]) {
    FFCleanupCount *count = [status countOfGroup:group.identifier];
    NSUInteger listed = count.present + count.removed;
    NSString *said = count.removed == 0
      ? [self amount:count.present
               bytes:count.presentBytes
            measured:[status groupIsMeasured:group.identifier]]
      : [NSString stringWithFormat:@"%lu of %lu removed", (unsigned long)count.removed,
                                   (unsigned long)listed];
    [rows addObject:[FFRow rowWithTitle:group.title
                                 detail:said
                                 action:^{
                                   FFCleanupGroupController *page =
                                     [[FFCleanupGroupController alloc] initWithGroup:group];
                                   [weak.navigationController pushViewController:page animated:YES];
                                 }]];
  }
  return [FFSection sectionWithTitle:@"What It Removes" rows:rows footer:nil];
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
      [said addObject:[NSString stringWithFormat:@"%@ left as they were. The first: %@",
                                                 FFThings(problems.count), problems.firstObject]];
    }
  }
  if ([store listAwaitsRestart:FFListStock]) {
    [said addObject:@"The newest removals have not been through a restart. If the device "
                    @"cannot be reached after its next restart, they are put back by "
                    @"themselves."];
  }
  return said.count > 0 ? [said componentsJoinedByString:@"\n\n"] : nil;
}

- (FFSection *)actionSection {
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  __weak FFCleanupController *weak = self;
  FFCleanupCount *total = [self status].total;
  BOOL idle = ![self working];
  if (idle && total.present > 0) {
    NSString *message = [NSString stringWithFormat:@"%@ will be copied to the data volume and "
                                                   @"deleted from the system volume.%@",
                                                   FFThings(total.present), [self caution]];
    [rows addObject:[FFRow buttonWithTitle:@"Remove Stock Apps and Services"
                               destructive:YES
                                    action:^{
                                      [weak ask:FFVerbRemove title:@"Remove" message:message];
                                    }]];
  }
  if (idle && total.removed > 0) {
    NSString *message = [NSString stringWithFormat:@"%@ will be copied back to where they were.",
                                                   FFThings(total.removed)];
    [rows addObject:[FFRow buttonWithTitle:@"Put Everything Back"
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
  return @[ [self summarySection], [self groupSection], [self actionSection] ];
}

@end
